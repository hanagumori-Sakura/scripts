--[[
     ~ Earth Spirit Pro
     ~ Full Earth Spirit hero script: combo, save, insec, escape, visuals and auto-update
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
		esp_trade_key = "Trade",
		esp_trade_key_tip = "One trade without a roll or chase. Hold through the return, release to rearm.",
		esp_bind_trade_name = "Earth Spirit | Trade",
		esp_detail_plain = "Off",
		esp_detail_compact = "Compact",
		esp_detail_training = "Training",
		esp_last_attempt = "Last attempt",
		esp_last_attempt_tip = "Show or hide the last attempt after leaving the menu. A new action closes it.",
		esp_play_style = "Play style",
		esp_style_fast = "Aggressive",
		esp_style_auto = "Adaptive",
		esp_style_safe = "Cautious",
		esp_play_style_tip = "Aggressive commits and pursues sooner. Adaptive checks support and mana. Cautious saves W and limits solo chases. Minimum stones for attacks: 0 / 1 / 2. Your opener and higher reserve still apply.",
		esp_smart_entry = "Check entry risk",
		esp_smart_entry_tip = "Check health, mana, backup and towers before W or Blink. Applies to Adaptive opening and to every opener in Adaptive and Cautious play styles.",
		esp_entry_margin = "Entry caution",
		esp_entry_margin_tip = "Lower values allow more aggressive entries. Higher values save W for escaping more often.",
		esp_stone_chain = "Track a stone",
		esp_stone_chain_tip = "Track the same moving stone between Q and E in Combo. Trade has its own return option.",
		esp_shared_silence = "Shared silence via R",
		esp_shared_silence_tip = "Compare Grip routes through magnetized targets.",
		esp_combat_interrupt = "Interrupt in Combo",
		esp_combat_interrupt_tip = "Use a timely E against a channel, then resume on the selected target.",
		esp_mag_early_spread = "Spread R early",
		esp_mag_early_spread_tip = "Use a spare stone before enemies separate. Keeps one more stone for the next refresh.",
		esp_mag_early_min = "New targets for R",
		esp_mag_early_min_tip = "Minimum new enemies for early spread. Does not affect normal refresh.",
		esp_smart_landing = "Assess landing",
		esp_smart_landing_tip = "Compare landing spots and risk to allies. Cursor mode keeps your direction.",
		esp_trade_return = "Grip during Trade",
		esp_trade_return_tip = "Allow an E return when W mana can be preserved.",
		esp_creep_hint = "Grip creep hint",
		esp_creep_hint_tip = "In training, suggest a silence without a stone. Target the creep manually.",
		esp_distiller_pct = "Heal below, % HP",
		esp_distiller_pct_tip = "Heal below this threshold. Self-healing is capped at 35%.",
		esp_hud_detail = "Combat hints",
		esp_hud_detail_tip = "Enable Keybinds Panel for the action line. Training adds markers on the map.",
		esp_kb_trade = "Trade",
		esp_hud_aghs = "AGHS",
		esp_hud_hit = "W contact",
		esp_hud_bind = "Set a Combo key",
		esp_hud_stop = "STOP sent",
		esp_hud_cd = "%s in %.1f s",
		esp_hud_blocked = "Blocking W",
		esp_hud_mana = "low mana",
		esp_hud_miss = "W off course",
		esp_hud_risk = "W risky",
		esp_hud_sent = "Sent",
		esp_hud_range = "E needs %d more",
		esp_hud_trade_q = "Q sent · W held",
		esp_hud_uncertain = "W unconfirmed",
		esp_hud_channel = "interrupt",
		esp_hud_wave = "Q may hit creeps",
		esp_hud_peel = "Q push away?",
		esp_hud_target = "Target",
		esp_hud_ally = "Aim at an ally",
		esp_hud_enemy = "Aim at an enemy",
		esp_hud_creep = "E via creep?",
		esp_hud_chosen = "Selected",
		esp_hud_order = "Order",
		esp_hud_none = "None",
		esp_hud_recipient = "Order target",
		esp_hud_prediction = "W forecast",
		esp_hud_contact = "First contact",
		esp_hud_unknown = "Unknown",
		esp_hud_charges = "Stones before / after",
		esp_hud_follow = "Next order",
		esp_hud_empty = "No attempts yet",
		esp_hud_last = "Last attempt",
		esp_hud_items_off = "Items disabled",
		esp_hud_neutral_off = "Neutrals disabled",
		esp_hud_shield_off = "Linken breaking disabled",
		esp_hud_shield = "POP",
		esp_hud_shield_only = "Linken only",
		esp_hud_both = "Combo + Linken",
		esp_hud_locked = "E blocked by control",
		esp_save_range = "Save needs %d more",
		esp_save_wait = "Q and F unavailable",
		esp_save_angle = "Line up Q",
		esp_save_done = "Duel over",
		esp_save_block = "No safe kick",
		esp_save_repress = "Press Combo again",
		esp_hud_near = "R nearby %d",
		esp_grp_hero = "Hero Settings",
		esp_grp_target = "Target Selector",
		esp_grp_hnr = "Hit & Run",
		esp_grp_ind = "Indicators & HUD",
		esp_lbl_binds = "Extra Keybinds",
		esp_gear_binds = "Extra Keybinds",
		esp_lbl_spells = "Ability Settings",
		esp_gear_spells = "Ability Settings",
		esp_lbl_combo = "Combo & Roll",
		esp_gear_combo = "Combo & Roll",
		esp_lbl_mag = "Smart Magnetize",
		esp_gear_mag = "Smart Magnetize",
		esp_lbl_insec = "Kickback & Kidnap",
		esp_gear_insec = "Kickback & Kidnap",
		esp_upd_version = "Current version: %s",
		esp_group_main = "Hero and Keybinds",
		esp_group_abilities = "Abilities and Stones",
		esp_group_items = "Items Settings",
		esp_group_combo = "Combo and roll",
		esp_group_magnetize = "Smart Magnetize",
		esp_group_insec = "Kickback and Kidnap",
		esp_group_save = "Save, Escape & Utility",
		esp_group_visuals = "Visuals and HUD",
		esp_group_inventory = "Inventory Badges",
		esp_group_update = "Update",

		esp_enable = "Enable",
		esp_enable_tip = "Assign keys below and hold one to act. Manual assist, auto interrupt and timed landings can work without a bind. See Combat and Panel settings.",
		esp_gear_extra = "Presets and Debug",
		esp_role_preset = "Role Preset",
		esp_role_preset_tip = "Quick starting profile for Mid/Core, Offlane, or Support Save.\nKeeps your hotkeys intact.",
		esp_preset_mid = "Mid / Core",
		esp_preset_offlane = "Offlane",
		esp_preset_support = "Support Save",
		esp_apply_preset = "Apply Preset",
		esp_apply_preset_tip = "Saves your current combat settings and applies the selected role preset.",
		esp_repair_preset = "Archive damaged backup",
		esp_repair_preset_tip = "Keep the damaged data separately and save the current settings instead. Select Apply again.",
		esp_preset_error = "Could not save or restore the preset",
		esp_restore_preset = "Restore Previous",
		esp_restore_preset_tip = "Restores the combat settings saved before applying a preset.",
		esp_debug_trace = "Debug Combat Trace",
		esp_debug_trace_tip = "Log decisions, external orders, mode, health, mana, stones and ping. Enables Last attempt in Panel Settings.",

		esp_combo_key = "Combo Key",
		esp_combo_key_tip = "Hold over an enemy to set up a kill. W closes in and stuns, R affects nearby heroes, E silences and Q slows with a stone. Release to stop chasing.",
		esp_insec_key = "Insec / Kickback Key",
		esp_insec_key_tip = "Hold to roll or Blink in and kick the target\ntoward the chosen vector (or Aghs kidnap 2000u).",
		esp_save_key = "Ally Save Key",
		esp_save_key_tip = "Hold to approach an ally and rescue with E, Q or F.\nDuring Duel use Q up close or protect with F and approach for a kick.",
		esp_escape_key = "Escape Roll Key",
		esp_escape_key_tip = "Hold to roll out toward cursor or base.\nOptionally kicks a bodyblocking enemy first.",

		esp_bind_combo_name = "Earth Spirit Pro: Combo",
		esp_bind_insec_name = "Earth Spirit Pro: Insec Kick",
		esp_bind_save_name = "Earth Spirit Pro: Ally Save",
		esp_bind_escape_name = "Earth Spirit Pro: Escape Roll",

		esp_combo_abilities = "Combo Abilities",
		esp_combo_abilities_tip = "F authorizes Enchant Remnant on stones only. Also enable Stone Burst. Insec and Save have separate controls.",
		esp_stone_reserve = "Stone Reserve",
		esp_stone_reserve_tip = "Keep at least this many stones. Play style can raise the attack reserve to 1 or 2. Amber shows the effective reserve.",
		esp_stone_burst_f = "Stone Burst (F on own stone)",
		esp_stone_burst_f_tip = "With Aghanim's Scepter, Enchant your own stone (5s CD)\nfor extra 450 AoE burst. Requires F enabled in Combo Abilities.",
		esp_manual_w = "Manual W",
		esp_manual_w_click = "By click",
		esp_manual_w_long = "Always D",
		esp_manual_w_tip = "Off by default. Requires Manual Cast Assist. By click picks the closer roll distance or boosts for a hero at the click. Always D also boosts short rolls. Reuses stones on the path. Only affects manual W.",
		esp_manual_assist = "Manual Cast Assist",
		esp_manual_assist_tip = "Helps with manual Q, W and E and can use the last stone. Manual W is off by default and can be enabled below. Q skips auto-placement when aimed at a grab or an existing stone.",

		esp_items_enable = "Use active items",
		esp_items_enable_tip = "Master switch for active items, including Escape and interrupts.",
		esp_lbl_items_usage = "Items Usage",
		esp_lbl_items_usage_tip = "Select active combat and neutral items grouped by category.",
		esp_gear_items_usage = "Items Usage",
		esp_items_important = "Important Items",
		esp_items_important_tip = "Core initiation, hard disables, BKB and Blink.\nDeselect an item to cast it manually.",
		esp_items_semi = "Semi-important Items",
		esp_items_semi_tip = "Damage amplifiers, Vessel, Shiva, Bloodstone and disarms.",
		esp_items_other = "Other Items",
		esp_items_other_tip = "Situational defense, dispels, Eul setup and channeled stuns.\nEscape has its own separate list.",
		esp_items_extra = "Additional Items",
		esp_items_extra_tip = "Early charges (Urn, Distiller, Blood Grenade) and team auras (Pipe, Crimson, Greaves, Mekansm, Bearing).",
		esp_lbl_team_items = "Team Items",
		esp_lbl_team_items_tip = "Thresholds for Pipe, Crimson, Greaves/Mekansm, Bearing, Shiva and Distiller ally heal.",
		esp_gear_team_items = "Team Items",
		esp_team_pipe = "Pipe of Insight (allies)",
		esp_team_pipe_tip = "Minimum allied heroes (including self) within 1200u to cast Pipe.",
		esp_team_crimson = "Crimson Guard (allies)",
		esp_team_crimson_tip = "Minimum allied heroes (including self) within 1200u to cast Crimson Guard.",
		esp_team_greaves = "Mek / Greaves (injured)",
		esp_team_greaves_tip = "Minimum injured allies (<= 75% HP) within 1200u. Also casts at <= 55% self HP or Greaves self-dispel.",
		esp_team_bearing = "Boots of Bearing (allies)",
		esp_team_bearing_tip = "Minimum allied heroes (including self) within 1200u during a fight.",
		esp_team_shivas = "Shiva's Guard (enemies)",
		esp_team_shivas_tip = "Minimum vulnerable enemies within blast radius to cast Shiva's Guard.",
		esp_lbl_items_cond = "Items Conditions",
		esp_lbl_items_cond_tip = "Global item switches and HP / distance thresholds for BKB, Bloodstone, Blade Mail and Blood Grenade.",
		esp_gear_items_cond = "Items Conditions",
		esp_blade_mail_hp = "Blade Mail below, % HP",
		esp_blade_mail_hp_tip = "Cast Blade Mail in combat when your health is at or below this percentage.",
		esp_lbl_linken = "Linken Breaker",
		esp_lbl_linken_tip = "Linken's Sphere pop order and Lotus Orb / Counterspell reflection protection.",
		esp_bkb_distance = "BKB threat range",
		esp_bkb_distance_tip = "In Combo, save BKB against a lone idle target near allies or before a kick.\nLow HP, roots, silence, an enemy cast or a second nearby threat can still trigger BKB.",
		esp_bloodstone_hp = "Bloodstone below, % HP",
		esp_bloodstone_hp_tip = "Requires actual damage potential from Magnetize or a committed roll or stone. Without Magnetize the limit is 78%.",
		esp_grenade_hp = "Min HP for Blood Grenade",
		esp_grenade_hp_tip = "Keep at least this much HP after paying the 75 HP cost\nand losing the last grenade's bonus health.",
		esp_distiller_ally = "Distiller heals",
		esp_distiller_ally_tip = "Independent toggle allowing Essence Distiller\nto heal injured allies without changing enemy offense.",
		esp_linken_enable = "Break Linken's Sphere",
		esp_linken_enable_tip = "Pop enemy Linken's Sphere with a permitted cheap item\nbefore Enchant Remnant or targeted disables.\nRequires active items. Reflect protection works separately.",
		esp_gear_linken = "Linken Breaker",
		esp_linken_items = "Linken Pop Order",
		esp_linken_items_tip = "Drag to order shield breakers. A disabled Combo item can still break a shield if enabled here.",
		esp_reflect_safe = "Respect Lotus / Counterspell",
		esp_reflect_safe_tip = "Avoid casting Enchant Remnant or risky targeted items\ninto active Lotus Orb or Anti-Mage Counterspell.",
		esp_neutrals_enable = "Use Neutral Items",
		esp_neutrals_enable_tip = "Allow active Patch 7.42 neutral items during combat.",
		esp_neutral_items = "Neutral Items",
		esp_neutral_items_tip = "Combat pool: 18 of 20 active Patch 7.42 neutrals (excludes Red Ledger and Stonefeather Satchel).\nHover each item for usage details.",

		esp_target_mode = "Combo target",
		esp_target_mode_tip = "Hold locks the first enemy until release. A brief loss of vision pauses the combo. Cursor keeps the old selection rules.",
		esp_target_hold = "Hold",
		esp_target_follow = "Cursor",
		esp_save_mode = "Manual save",
		esp_save_mode_tip = "Only the Save key. Aim within 130 of an ally. F first falls back to another safe action. F only casts Enchant Remnant without moving the ally. Requires Aghs saves enabled.",
		esp_save_first = "F first",
		esp_save_only = "F only",
		esp_hud_focus = "Locked",
		esp_hud_hidden = "Out of sight",
		esp_hud_lost = "Release to retarget",
		esp_hud_entry = "Waiting to engage",
		esp_hud_chain = "Waiting for stun end",
		esp_hud_blink = "Saving W after Blink",
		esp_hud_hit_first = "Attack first",
		esp_hud_finish_w = "W to finish",
		esp_hud_peel_w = "W to protect",
		esp_hud_link_w = "W to chain",
		esp_hud_chase_w = "W to chase",
		esp_hud_late = "W too late",
		esp_hud_zone = "Unsafe roll path",
		esp_hud_immune = "Debuff immune",
		esp_hud_wait_f = "F unavailable",
		esp_hud_f_off = "Enable F saves",
		esp_hud_f_aghs = "Need Aghanim",
		esp_hud_f_channel = "Ally channeling",
		esp_hud_f_silence = "Silenced",
		esp_hud_f_invuln = "Ally invulnerable",
		esp_hud_cast_f = "Casting F",
		esp_hud_statue = "Ally in stone",
		esp_hud_bad_spot = "Unsafe landing",
		esp_hud_keep_f = "Holding position",
		esp_hud_grip = "Pulling ally",
		esp_combo_mode = "Combo",
		esp_combo_mode_tip = "Adaptive picks the opener from the target and position. E first prefers silence. W first prefers a roll. The Combo key can also choose a different action when Auto-select is enabled.",
		esp_cm_adaptive = "Adaptive",
		esp_cm_silence = "E first",
		esp_cm_roll = "W first",
		esp_combo_opener = "Open with",
		esp_chain_cc = "Chain CC (No Overlap)",
		esp_chain_cc_tip = "Delay E to minimize overlap with an existing stun when timing and range allow.",
		esp_single_stone_eco = "Single-Stone Economy",
		esp_single_stone_eco_tip = "Save charges by waiting for a suitable stone before a second cast.",
		esp_roll_cast_guard = "Roll Cast Guard",
		esp_roll_cast_guard_tip = "Requests STOP during the W windup if the target or route becomes invalid. A STOP order does not confirm cancellation.",
		esp_roll_late_stone = "Late Stone in Roll",
		esp_roll_late_stone_tip = "Drops the Stone Remnant late inside W's 0.6s windup\nso enemies get less reaction time and stones aren't wasted.",
		esp_cross_silence = "Cross-Silence Saver",
		esp_cross_silence_tip = "Consider silencing a nearby saver when the main target is already controlled.",
		esp_orbwalk = "Attack Between Spells",
		esp_orbwalk_tip = "Weave right-clicks and chasing movement\nbetween spell cooldowns.",
		esp_cursor_radius = "Target Search Radius",
		esp_cursor_radius_tip = "Maximum distance from cursor when acquiring a target.",

		esp_mag_mode = "Magnetize",
		esp_mag_mode_tip = "Smart favors fights and finishes. Combo Only requires active Combo.\nAlways keeps a reserve. Off disables automatic refresh and spread.\nEscape, Save and Trade take priority.",
		esp_mm_smart = "Smart",
		esp_mm_combo = "Combo Only",
		esp_mm_always = "Always",
		esp_mm_off = "Off",
		esp_mag_skip_bkb = "Save R and D vs BKB",
		esp_mag_skip_bkb_tip = "Skip R and refresh stones against an isolated debuff-immune enemy. Check immunity expiry and vulnerable enemies in spread range. Your own BKB does not stop the combo.",
		esp_mag_spread_group = "Prefer Group Spread",
		esp_mag_spread_group_tip = "Place refresh stones between enemies to hit\nand spread Magnetize to multiple heroes at once.",

		esp_insec_vector = "Kick vector",
		esp_insec_vector_tip = "Combo in Auto keeps the enemy near teammates. Otherwise it prefers a ready ally.\nOnly a regular Q can send an isolated target to a tower. Select Tower for a long tower kick.\nUse Insec for a cursor kick.",
		esp_iv_auto = "Auto",
		esp_iv_ally = "To Ally",
		esp_iv_tower = "Tower / base",
		esp_iv_cursor = "To Cursor",
		esp_insec_use_aghs = "Use Aghs Kidnap (F -> Q)",
		esp_insec_use_aghs_tip = "Allow F on an enemy before a long kick in Combo and Insec.\nAuto-select needs Q enabled. The F icon in Combo Abilities only controls Stone Burst.",
		esp_insec_use_blink = "Blink for Insec",
		esp_insec_use_blink_tip = "Allow Blink on Insec regardless of its Combo badge. Requires global items, ready Q and enough mana.",
		esp_insec_silence_after = "Silence after kick",
		esp_insec_silence_after_tip = "Follow kickback with E silence so AM/Void/QoP\ncannot escape from under your tower or team.",
		esp_insec_protect_ranged = "Protect ranged allies",
		esp_insec_protect_ranged_tip = "Land melee threats 320-500u in front of fragile ranged cores\ninstead of dropping an Ursa/Axe on their face.",
		esp_insec_ally_prio = "Kick toward",
		esp_insec_ally_prio_tip = "Choose the recipient of a kick. For Selected, first select an allied hero, then put the cursor on the enemy.",
		esp_ia_auto = "Auto",
		esp_ia_core = "Core",
		esp_ia_closest = "Nearest",
		esp_ia_selected = "Selected",

		esp_save_auto = "Auto-Save Allies",
		esp_save_auto_tip = "With action keys up, E can rescue a hooked, disabled or taunted ally or pull them out of a confirmed hazard. Checks range and landing. Shard extends reach. During Combo hold Save.",
		esp_save_blink = "Blink to save",
		esp_save_blink_tip = "Only while holding Save. Use an enabled Blink if the ally needs help and a rescue is ready after landing.",
		esp_save_roll = "Roll to save",
		esp_save_roll_tip = "Only while holding Save. Stun the caster or close the gap for a rescue. Avoid known Chronospheres and Black Holes.",
		esp_save_allow_q = "Allow Q Kick Save",
		esp_save_allow_q_tip = "Kick a nearby ally to safety. During Duel, prefer Q in range. Grip cannot pull the ally out.",
		esp_save_allow_aghs = "Allow Aghs Save (F)",
		esp_save_allow_aghs_tip = "Allow F to protect an ally. After the transformation check whether Q or E will move them to safety.",
		esp_escape_kick_blocker = "Kick Bodyblocker",
		esp_escape_kick_blocker_tip = "Kick an enemy blocking your escape path with Q\nbefore starting Rolling Boulder (W).",
		esp_escape_dir = "Escape",
		esp_escape_dir_tip = "Hold Escape to retreat toward your cursor or your fountain. This also steers Wind Waker.",
		esp_ed_cursor = "To Cursor",
		esp_ed_base = "To fountain",
esp_escape_items = "Escape items",
esp_escape_items_tip = "Hold Escape to use these on yourself under threat. Force and Pike wait for your facing. Wind Waker follows your direction. Eul is a last resort. Shadow Blade and Silver Edge hide you, Phase Boots help you run. Optional Ghost protects against an incoming attack.",
esp_escape_eul_hp = "Eul up to, % HP",
esp_escape_eul_hp_tip = "Only under immediate threat after other exits fail. A safe Blink must be ready by landing to justify waiting for it.",
esp_hud_escape_only = "Escape only",
esp_hud_escape_lk = "Escape + Linken",
esp_hud_escape_combo = "Combo + Escape",
esp_hud_escape_all = "Combo + Escape + Linken",
		esp_timed_stasis = "Time Eul / Banish / TP",
		esp_timed_stasis_tip = "Time W or E for a confirmed enemy stasis end, respawn or teleport. Unverified teleport events do not trigger a move.",
		esp_auto_interrupt = "Interrupt channels",
		esp_auto_interrupt_tip = "Interrupt enemy channels with E, enabled disables or W. Save targets the caster holding your ally. Q can stop Pulverize. During an automatic Grip on a grab, the last ground move may wait up to 0.3s for E. Stop cancels it.",

		esp_draw_enable = "Enable Visuals",
		esp_draw_enable_tip = "Master switch for world indicators and HUD overlays.",
		esp_hud_style = "HUD Style",
		esp_hud_style_tip = "Visual theme style synced live with Umbrella Menu.Style().",
		esp_hs_minimal = "Minimal",
		esp_hs_classic = "Classic",
		esp_hs_glow = "Glow",
		esp_hs_arcane = "Arcane",
		esp_target_marker = "Target marker",
		esp_target_marker_tip = "A gold chevron marks the selected enemy. Blue marks the ally selected for a save.",
		esp_draw_insec_arrow = "Kick direction",
		esp_draw_insec_arrow_tip = "Preview the planned kick direction and landing point.",
		esp_draw_e_ranges = "Dual E Range Rings",
		esp_draw_e_ranges_tip = "Show both stone-pull range (1000-1300)\nand shorter ally-pull range (550-700, +50% Shard).",
		esp_draw_keybinds = "Keybinds Panel",
		esp_draw_keybinds_tip = "Shows assigned keys only and remaining Stone Remnant charges. White means available, amber means reserve, red means empty.",
		esp_hide_under_menu = "Hide Under Menu",
		esp_hide_under_menu_tip = "Hide overlays and badges while the Umbrella menu is open.",

		esp_inv_badges = "Item badges",
		esp_inv_badges_tip = "Release on the badge to toggle all selected item roles. Ctrl is required with protection on. POP means shield only. Hover a red underline to see which group is disabled.",
		esp_inv_badge_ctrl = "Ctrl + click badges",
		esp_inv_badge_ctrl_tip = "Hold Ctrl when clicking an item badge. Panel dragging has a separate setting.",

		esp_badge_on = "ON",
		esp_badge_off = "OFF",
		esp_kb_hdr = "Earth Spirit Pro",
		esp_kb_combo = "Combo",
		esp_kb_insec = "Insec",
		esp_kb_save = "Ally Save",
		esp_kb_escape = "Escape",
		esp_kb_stones = "Stones %d",
		esp_e_range_mode = "E ranges",
		esp_e_range_mode_tip = "Blue shows how far E can pull an ally. Dashed amber shows the stone range. Auto shows the ally range during Save and the stone range during Combo or Trade.",
		esp_e_range_off = "Off",
		esp_e_range_auto = "Auto",
		esp_e_range_both = "Both",
		esp_e_range_stone = "Stone",
		esp_e_range_ally = "Ally",
		esp_hud_drag_mode = "Move HUD",
		esp_hud_drag_mode_tip = "The panel stays fixed until you choose a drag shortcut. Hold it over the keybinds panel and drag. The position is saved on release.",
		esp_hud_drag_lock = "Locked",
		esp_hud_drag_ctrl = "Ctrl + LMB",
		esp_hud_drag_plain = "LMB",
		esp_kb_reserve = "Reserve",
		esp_kb_short = "ES",
		esp_two_keys = "Auto-select on Combo",
		esp_two_keys_tip = "Hold Combo on an enemy to engage, trade or kick to an ally or tower. Start on an endangered ally to save them. Manual keys take priority.",
		esp_vis_fountain = "FOUNTAIN",
		esp_vis_tower = "TOWER",
		esp_vis_ally = "ALLY",
		esp_vis_cursor = "CURSOR",
		esp_vis_aghs_tag = "AGHS 2000",
		esp_ring_stone = "E Stone",
		esp_ring_ally = "E Ally",
		esp_ring_ally_shard = "E Ally (Shard)",

		esp_nt_ash_legion_shield = "Physical barrier in close combat.",
		esp_nt_kobold_cup = "Movement speed burst for chasing or escaping.",
		esp_nt_pogo_stick = "Short directional hop to close gaps or cross terrain.",
		esp_nt_polliwog_charm = "Health regeneration on injured Earth Spirit.",
		esp_nt_seeds_of_serenity = "Creates a healing ground area under Earth Spirit.",
		esp_nt_brick = "Targeted nuke damage against an enemy or barrier.",
		esp_nt_crippling_crossbow = "Slows the target and reduces healing.",
		esp_nt_jidi_pollen_bag = "AoE poison damage and healing reduction nearby.",
		esp_nt_mana_draught = "Restores mana before engaging (damage can interrupt).",
		esp_nt_metamorphic_mandible = "Extra move speed at the cost of armor.",
		esp_nt_psychic_headband = "Pushes an enemy back for peel or repositioning.",
		esp_nt_idol_of_screeauk = "Evasion and slow resistance during combat.",
		esp_nt_demonicon = "Summons warriors near the engaged enemy.",
		esp_nt_fallen_sky = "Long-range meteor leap stun onto a controlled target.",
		esp_nt_flicker = "Short defensive blink and dispel when rooted or cornered.",
		esp_nt_heavy_blade = "Witchbane: dispels enemy buffs or removes roots on self.",
		esp_nt_minotaur_horn = "Debuff immunity during close-range initiation.",
		esp_nt_riftshadow_prism = "Creates a controllable illusion when healthy.",

		esp_upd_mode = "Mode",
		esp_upd_mode_tip = "Ask: shows a compact card with changelog and choice.\nAuto: installs silently in main menu.\nOff: manual check only.",
		esp_upd_m_ask = "Ask me",
		esp_upd_m_auto = "Auto",
		esp_upd_m_off = "Off",
		esp_upd_status_lbl = "v1.0.1",
		esp_upd_check = "Check / Update",
		esp_upd_check_tip = "Check GitHub for a newer version and open the update card if available.",
		esp_upd_changelog = "What's New",
		esp_upd_changelog_tip = "Open a compact summary of changes for the current or available version.",
		esp_upd_reload = "Reload Scripts",
		esp_upd_reload_tip = "Reload Umbrella scripts now to apply the downloaded update.",
		esp_upd_st_idle = "%s (latest)",
		esp_upd_st_checking = "%s (checking...)",
		esp_upd_st_downloading = "Downloading %s...",
		esp_upd_st_avail = "Available: %s",
		esp_upd_st_ready = "Installed %s (reload)",
		esp_upd_st_err = "%s (no response)",
		esp_upd_st_nowrite = "%s (write error)",
		esp_upd_st_off = "%s (auto off)",
		esp_upd_st_dup = "%s (duplicates: %d)",
		esp_upd_card_title = "Earth Spirit Pro",
		esp_upd_card_sub_avail = "Update available",
		esp_upd_card_sub_done = "Updated",
		esp_upd_card_sub_cur = "What's new",
		esp_upd_card_dl = "Downloading update...",
		esp_upd_card_ready = "Update installed. Reload scripts to apply.",
		esp_upd_card_fallback = "Stability fixes and small improvements.",
		esp_upd_btn_update = "Update",
		esp_upd_btn_later = "Later",
		esp_upd_btn_skip = "Skip",
		esp_upd_btn_reload = "Reload now",
		esp_upd_btn_ok = "Got it",
		esp_upd_toast_ready = "[Earth Spirit Pro] Updated to %s! Reloading...",
		esp_upd_toast_ready_manual = "[Earth Spirit Pro] Updated to %s! Click Reload to apply.",
		esp_upd_toast_avail = "[Earth Spirit Pro] New version %s is available",
		esp_upd_toast_latest = "[Earth Spirit Pro] Already on the latest version (%s)",
		esp_upd_toast_dedup = "[Earth Spirit Pro] Removed %d duplicate copy(ies), kept %s.",
		esp_upd_toast_dedup_lock = "[Earth Spirit Pro] Kept %d differing, unverified or locked copy/copies. Compare files before removing any.",
	},
	ru = {
		esp_trade_key = "Размен",
		esp_trade_key_tip = "Один размен без W и погони. Держи до возврата камня, отпусти для новой попытки.",
		esp_bind_trade_name = "Earth Spirit | Размен",
		esp_detail_plain = "Выкл",
		esp_detail_compact = "Кратко",
		esp_detail_training = "Учебный",
		esp_last_attempt = "Последняя попытка",
		esp_last_attempt_tip = "Показать или скрыть разбор после выхода из меню. Новое действие закроет его.",
		esp_play_style = "Стиль игры",
		esp_style_fast = "Агрессивный",
		esp_style_auto = "Адаптивный",
		esp_style_safe = "Осторожный",
		esp_play_style_tip = "Агрессивный чаще входит в бой и догоняет. Адаптивный учитывает поддержку и ману. Осторожный бережёт W и реже преследует в одиночку. Резерв для атаки по порядку 0 / 1 / 2. Больший ручной резерв и выбор первого навыка сохраняются.",
		esp_smart_entry = "Оценка риска входа",
		esp_smart_entry_tip = "Учитывать здоровье, ману, помощь союзников и башни перед W и Blink. Работает при адаптивном старте. В адаптивном и осторожном стилях работает также с приоритетом E или W.",
		esp_entry_margin = "Осторожность",
		esp_entry_margin_tip = "Низкое значение разрешает более агрессивный вход. Высокое чаще сохраняет W для отхода.",
		esp_stone_chain = "Возврат камня Q и E",
		esp_stone_chain_tip = "Следить за тем же камнем между Q и E в комбо. У размена отдельное разрешение на возврат.",
		esp_shared_silence = "Общий сайленс R",
		esp_shared_silence_tip = "Сравнивать доступные линии E по целям под Magnetize.",
		esp_combat_interrupt = "Прерывать в комбо",
		esp_combat_interrupt_tip = "При своевременном E прервать опасное заклинание и вернуться к выбранной цели.",
		esp_mag_early_spread = "Ранний перенос R",
		esp_mag_early_spread_tip = "Перенести R с помощью D до того, как враги разойдутся. Сохраняет ещё один камень для следующего продления.",
		esp_mag_early_min = "Новых целей для R",
		esp_mag_early_min_tip = "Минимум новых врагов для раннего переноса. На обычное продление не влияет.",
		esp_smart_landing = "Проверять посадку",
		esp_smart_landing_tip = "Сравнивать место приземления и риск для союзников. В режиме к курсору направление задаёшь ты.",
		esp_trade_return = "Размен с возвратом E",
		esp_trade_return_tip = "Разрешить вернуть камень через врага, если останется мана на W.",
		esp_creep_hint = "Подсказка E по крипу",
		esp_creep_hint_tip = "В учебном режиме показать возможность сайленса без D. Выбор крипа остаётся ручным.",
		esp_distiller_pct = "Лечить ниже, % HP",
		esp_distiller_pct_tip = "Лечить союзника ниже этого порога. Для себя действует предел 35%.",
		esp_hud_detail = "Подсказки",
		esp_hud_detail_tip = "Для строки с целью и действием включи Панель биндов. Учебный режим добавляет подсветку на поле.",
		esp_kb_trade = "Размен",
		esp_hud_aghs = "АГАНИМ",
		esp_hud_hit = "Попадание W",
		esp_hud_bind = "Назначь клавишу комбо",
		esp_hud_stop = "Отправлен STOP",
		esp_hud_cd = "%s через %.1f с",
		esp_hud_blocked = "На пути W",
		esp_hud_mana = "нет маны",
		esp_hud_miss = "W мимо цели",
		esp_hud_risk = "Опасный вход W",
		esp_hud_sent = "Отправлен",
		esp_hud_range = "До E ещё %d",
		esp_hud_trade_q = "Q отдан · W сохранён",
		esp_hud_uncertain = "W без подтверждения",
		esp_hud_channel = "прервать",
		esp_hud_wave = "Q заденет крипов?",
		esp_hud_peel = "Q оттолкнуть?",
		esp_hud_target = "Цель",
		esp_hud_ally = "Наведи на союзника",
		esp_hud_enemy = "Наведи на врага",
		esp_hud_creep = "E через крипа?",
		esp_hud_chosen = "Выбрана цель",
		esp_hud_order = "Приказ",
		esp_hud_none = "Нет",
		esp_hud_recipient = "Адресат",
		esp_hud_prediction = "Прогноз W",
		esp_hud_contact = "Первый контакт",
		esp_hud_unknown = "Неизвестен",
		esp_hud_charges = "Камни до / после",
		esp_hud_follow = "Следующий приказ",
		esp_hud_empty = "Попыток пока нет",
		esp_hud_last = "Последняя попытка",
		esp_hud_items_off = "Предметы отключены",
		esp_hud_neutral_off = "Нейтрали отключены",
		esp_hud_shield_off = "Сбитие Линки отключено",
		esp_hud_shield = "ЩИТ",
		esp_hud_shield_only = "Только сбитие Линки",
		esp_hud_both = "Комбо и сбитие Линки",
		esp_hud_locked = "Контроль мешает E",
		esp_save_range = "До сейва ещё %d",
		esp_save_wait = "Нет доступных Q и F",
		esp_save_angle = "Выход на пинок Q",
		esp_save_done = "Дуэль окончена",
		esp_save_block = "Нет угла для Q",
		esp_save_repress = "Зажми Комбо заново",
		esp_hud_near = "R рядом %d",
		esp_grp_hero = "Настройки героя",
		esp_grp_target = "Выбор цели",
		esp_grp_hnr = "Hit & Run",
		esp_grp_ind = "Индикаторы и HUD",
		esp_lbl_binds = "Дополнительные клавиши",
		esp_gear_binds = "Дополнительные клавиши",
		esp_lbl_spells = "Настройки способностей",
		esp_gear_spells = "Настройки способностей",
		esp_lbl_combo = "Комбо и перекат",
		esp_gear_combo = "Комбо и перекат",
		esp_lbl_mag = "Умный Magnetize",
		esp_gear_mag = "Умный Magnetize",
		esp_lbl_insec = "Откидка и похищение",
		esp_gear_insec = "Откидка и похищение",
		esp_upd_version = "Текущая версия: %s",
		esp_group_main = "Герой и клавиши",
		esp_group_abilities = "Способности и камни",
		esp_group_items = "Настройки предметов",
		esp_group_combo = "Комбо и перекат",
		esp_group_magnetize = "Умный Magnetize",
		esp_group_insec = "Откидка и похищение",
		esp_group_save = "Сейв, побег и утилиты",
		esp_group_visuals = "Визуалы и HUD",
		esp_group_inventory = "Метки инвентаря",
		esp_group_update = "Обновление",

		esp_enable = "Включить",
		esp_enable_tip = "Назначь клавиши ниже и удерживай для действия. Помощник Q/W/E, прерывания и тайминги могут работать без клавиш. Проверь настройки комбо и панели.",
		esp_gear_extra = "Пресеты и отладка",
		esp_role_preset = "Пресет роли",
		esp_role_preset_tip = "Быстрый профиль под Мид/Кора, Оффлейн или Саппорта.\nВаши клавиши сохраняются.",
		esp_preset_mid = "Мид / Кор",
		esp_preset_offlane = "Оффлейн",
		esp_preset_support = "Саппорт-сейвер",
		esp_apply_preset = "Применить пресет",
		esp_apply_preset_tip = "Сохраняет текущие боевые настройки и применяет выбранный пресет.",
		esp_repair_preset = "Сохранить старую копию",
		esp_repair_preset_tip = "Копия повреждена. Сохранить её отдельно и создать копию текущих настроек. Затем снова примените пресет.",
		esp_preset_error = "Не удалось записать или вернуть пресет",
		esp_restore_preset = "Вернуть прошлые",
		esp_restore_preset_tip = "Возвращает настройки, сохранённые до применения пресета.",
		esp_debug_trace = "Трассировка комбо",
		esp_debug_trace_tip = "Пишет в debug.log решения, внешние приказы, режим, здоровье, ману, камни и пинг. Открывает разбор последней попытки на вкладке панели.",

		esp_combo_key = "Клавиша комбо",
		esp_combo_key_tip = "Наведи курсор на врага и удерживай для атаки. W сближает и оглушает, R действует рядом, E даёт безмолвие, Q камнем замедляет. Отпусти для остановки погони.",
		esp_insec_key = "Клавиша откидки (Insec)",
		esp_insec_key_tip = "Удерживайте для влёта и пинка цели по вектору\n(с Аганимом похищает статую на 2000 ед.).",
		esp_save_key = "Клавиша сейва союзника",
		esp_save_key_tip = "Удерживай для подхода и сейва через E, Q или F.\nВ Дуэли вблизи сразу Q, на дистанции защита F и подход для пинка.",
		esp_escape_key = "Клавиша побега",
		esp_escape_key_tip = "Удерживайте для отката на W к курсору или базе.\nМожет сначала отпинывать врага-бодиблокера.",

		esp_bind_combo_name = "Earth Spirit Pro: Комбо",
		esp_bind_insec_name = "Earth Spirit Pro: Откидка (Insec)",
		esp_bind_save_name = "Earth Spirit Pro: Сейв союзника",
		esp_bind_escape_name = "Earth Spirit Pro: Побег",

		esp_combo_abilities = "Способности в комбо",
		esp_combo_abilities_tip = "F в этом списке отвечает только за бёрст по своему камню.\nДля пинка врага включи Q и опцию Похищение в настройках комбо. У сейва своё разрешение.",
		esp_stone_reserve = "Резерв камней",
		esp_stone_reserve_tip = "Минимум зарядов D для выхода или спасения. Стиль игры может поднять запас для атаки до 1 или 2. Итоговый резерв отмечен янтарным.",
		esp_stone_burst_f = "Бёрст по камню (F)",
		esp_stone_burst_f_tip = "С Аганимом кастует Enchant Remnant на свой камень (КД 5с)\nради доп. 450 AoE урона. Требует включённую F в Способностях в комбо.",
		esp_manual_w = "Ручной W",
		esp_manual_w_click = "По клику",
		esp_manual_w_long = "Всегда с D",
		esp_manual_w_tip = "По умолчанию выключено. Работает при включённом Помощнике ручных кастов. По клику выбирает ближайшую дальность или помогает достать врага в точке клика. Всегда с D усиливает и короткие перекаты. Камень на пути используется повторно. Только для ручного W.",
		esp_manual_assist = "Помощник ручных кастов",
		esp_manual_assist_tip = "Помогает с ручными Q, W и E и может потратить последний камень. Помощь для ручного W по умолчанию выключена и настраивается ниже. При наведении Q на участника захвата или готовый камень новый не ставится.",

		esp_items_enable = "Применять предметы",
		esp_items_enable_tip = "Общий переключатель активных предметов, включая отход и прерывания.",
		esp_lbl_items_usage = "Использование предметов",
		esp_lbl_items_usage_tip = "Выбор активных боевых и нейтральных предметов по категориям.",
		esp_gear_items_usage = "Использование предметов",
		esp_items_important = "Важные предметы",
		esp_items_important_tip = "Ключевая инициация, жёсткий контроль, BKB и Blink.\nСними выделение для ручного применения.",
		esp_items_semi = "Полу-важные предметы",
		esp_items_semi_tip = "Усилители урона, Vessel, Shiva, Bloodstone и дизармы.",
		esp_items_other = "Другие предметы",
		esp_items_other_tip = "Ситуативная защита, развеивание, сетап Eul и канальные станы.\nУ Побега отдельный список предметов.",
		esp_items_extra = "Дополнительные предметы",
		esp_items_extra_tip = "Ранние заряды (Urn, Distiller, Blood Grenade) и командные ауры (Pipe, Crimson, Greaves, Mekansm, Bearing).",
		esp_lbl_team_items = "Командные предметы",
		esp_lbl_team_items_tip = "Пороги для Pipe, Crimson, Greaves/Mekansm, Bearing, Shiva и лечения союзников Distiller.",
		esp_gear_team_items = "Командные предметы",
		esp_team_pipe = "Pipe of Insight (союзники)",
		esp_team_pipe_tip = "Минимум союзных героев (включая себя) в радиусе 1200 для Pipe.",
		esp_team_crimson = "Crimson Guard (союзники)",
		esp_team_crimson_tip = "Минимум союзных героев (включая себя) в радиусе 1200 для Crimson Guard.",
		esp_team_greaves = "Mek / Greaves (раненые)",
		esp_team_greaves_tip = "Минимум раненых союзников (<= 75% HP) в радиусе 1200. Также при <= 55% своего HP или снятии контроля Greaves.",
		esp_team_bearing = "Boots of Bearing (союзники)",
		esp_team_bearing_tip = "Минимум союзных героев (включая себя) в радиусе 1200 в бою.",
		esp_team_shivas = "Shiva's Guard (враги)",
		esp_team_shivas_tip = "Минимум уязвимых врагов в радиусе волны для Shiva's Guard.",
		esp_lbl_items_cond = "Условия предметов",
		esp_lbl_items_cond_tip = "Общие переключатели предметов и пороги HP / дистанции для BKB, Bloodstone, Blade Mail и Blood Grenade.",
		esp_gear_items_cond = "Условия предметов",
		esp_blade_mail_hp = "Blade Mail ниже, % HP",
		esp_blade_mail_hp_tip = "Прожимать Blade Mail в бою, когда здоровье не выше указанного порога.",
		esp_lbl_linken = "Сбитие Линки",
		esp_lbl_linken_tip = "Приоритет сбития Linken's Sphere и защита от Lotus Orb / Counterspell.",
		esp_bkb_distance = "BKB при угрозе ближе",
		esp_bkb_distance_tip = "Рядом с командой и перед пинком Комбо бережёт БКБ против одиночной пассивной цели.\nУчитывает низкое здоровье, корни, безмолвие, каст врага и вторую угрозу рядом.",
		esp_bloodstone_hp = "Bloodstone ниже, % HP",
		esp_bloodstone_hp_tip = "Нужны активный урон от R, начатый перекат или летящий камень. Без R верхний предел равен 78%.",
		esp_grenade_hp = "Мин. HP после гранаты",
		esp_grenade_hp_tip = "Сохранять не меньше указанного здоровья после цены 75 HP\nи потери бонуса последней Blood Grenade.",
		esp_distiller_ally = "Лечить через Distiller",
		esp_distiller_ally_tip = "Независимая настройка лечения союзников Essence Distiller.\nНе зависит от атаки по врагу.",
		esp_linken_enable = "Сбивать Linken's Sphere",
		esp_linken_enable_tip = "Сбивает вражескую Линку дешёвым предметом\nперед Enchant Remnant или таргетным контролем.\nТребует включённых предметов. Защита от отражения работает отдельно.",
		esp_gear_linken = "Сбитие Линки",
		esp_linken_items = "Порядок сбития Линки",
		esp_linken_items_tip = "Перетащи для изменения порядка. Выключенный в комбо предмет всё ещё может сбивать Линку, если разрешён здесь.",
		esp_reflect_safe = "Учитывать Lotus / Counterspell",
		esp_reflect_safe_tip = "Не кидает Enchant Remnant и опасные таргетные предметы\nв активный Lotus Orb или Anti-Mage Counterspell.",
		esp_neutrals_enable = "Нейтральные предметы",
		esp_neutrals_enable_tip = "Разрешить активные нейтральные предметы патча 7.42 в бою.",
		esp_neutral_items = "Нейтральные предметы",
		esp_neutral_items_tip = "Боевой пул: 18 из 20 активных нейтралок патча 7.42 (без Red Ledger и Stonefeather Satchel).\nНаведите на предмет для описания.",

		esp_target_mode = "Цель комбо",
		esp_target_mode_tip = "Фиксация удерживает первого врага до отпускания клавиши. При краткой потере обзора комбо ждёт. Вариант За курсором сохраняет прежний выбор цели.",
		esp_target_hold = "Фиксация",
		esp_target_follow = "За курсором",
		esp_save_mode = "Ручной сейв",
		esp_save_mode_tip = "Только для клавиши Сейв. Наведи курсор на союзника в радиусе 130. Сначала F допускает запасной сейв. Только F прячет в статую без выноса. Включи сейв Аганимом.",
		esp_save_first = "Сначала F",
		esp_save_only = "Только F",
		esp_hud_focus = "Цель закреплена",
		esp_hud_hidden = "Цель скрыта",
		esp_hud_lost = "Отпусти комбо",
		esp_hud_entry = "Жду входа",
		esp_hud_chain = "Жду конца стана",
		esp_hud_blink = "Берегу W после Blink",
		esp_hud_hit_first = "Добиваю ударом",
		esp_hud_finish_w = "Добиваю W",
		esp_hud_peel_w = "Защищаю через W",
		esp_hud_link_w = "Продлеваю стан W",
		esp_hud_chase_w = "Догоняю W",
		esp_hud_late = "W не успеет",
		esp_hud_zone = "Путь W опасен",
		esp_hud_immune = "Иммунитет к W",
		esp_hud_wait_f = "F недоступна",
		esp_hud_f_off = "Сейв F выключен",
		esp_hud_f_aghs = "Нужен Аганим",
		esp_hud_f_channel = "Союзник кастует",
		esp_hud_f_silence = "На мне сайленс",
		esp_hud_f_invuln = "Цель неуязвима",
		esp_hud_cast_f = "Применяю F",
		esp_hud_statue = "Союзник в статуе",
		esp_hud_bad_spot = "Опасная посадка",
		esp_hud_keep_f = "Оставляю на месте",
		esp_hud_grip = "Притягиваю E",
		esp_combo_mode = "Комбо",
		esp_combo_mode_tip = "Адаптивный режим выбирает способ входа по цели и позиции. Сначала E даёт приоритет безмолвию, Сначала W выбирает перекат.",
		esp_cm_adaptive = "Адаптивно",
		esp_cm_silence = "Сначала E",
		esp_cm_roll = "Сначала W",
		esp_combo_opener = "Начало атаки",
		esp_chain_cc = "Цепочка контроля",
		esp_chain_cc_tip = "Откладывать E к концу действующего стана, если позволяют время и дальность.",
		esp_single_stone_eco = "Экономия (1 камень)",
		esp_single_stone_eco_tip = "Экономить заряды, если перед вторым заклинанием можно дождаться подходящего камня.",
		esp_roll_cast_guard = "Отмена W (Cast Guard)",
		esp_roll_cast_guard_tip = "Запрашивает STOP при потере цели или перекрытии пути во время подготовки W. Факт отмены зависит от игры.",
		esp_roll_late_stone = "Поздний камень в W",
		esp_roll_late_stone_tip = "Ставит камень ближе к концу 0.6с замаха W,\nуменьшая время реакции врага и потери зарядов.",
		esp_cross_silence = "Сайленс сейвера",
		esp_cross_silence_tip = "Проверить, можно ли дать E по ближайшему спасателю, пока основная цель под контролем.",
		esp_orbwalk = "Удары между скиллами",
		esp_orbwalk_tip = "Добавляет тычки и преследование в окнах между кастами.",
		esp_cursor_radius = "Радиус поиска цели",
		esp_cursor_radius_tip = "Максимальное расстояние от курсора для захвата цели.",

		esp_mag_mode = "Продление R",
		esp_mag_mode_tip = "Умный учитывает драку и добивание. Только в комбо требует активного Комбо.\nВсегда сохраняет резерв. Выкл отключает продление и перенос.\nПобег, Сейв и Размен имеют приоритет.",
		esp_mm_smart = "Умный",
		esp_mm_combo = "Только в комбо",
		esp_mm_always = "Всегда",
		esp_mm_off = "Выкл",
		esp_mag_skip_bkb = "Беречь R и D при БКБ",
		esp_mag_skip_bkb_tip = "Если вражеская БКБ ещё действует, не тратит R и камень на одиночную цель. Учитывает окончание иммунитета и распространение на уязвимых врагов рядом. Своя БКБ не мешает комбо.",
		esp_mag_spread_group = "Ставить на группу",
		esp_mag_spread_group_tip = "Выбирает точку между врагами для одновременного\nпродления и распространения ульты.",

		esp_insec_vector = "Пинок",
		esp_insec_vector_tip = "В Авто Комбо оставит врага рядом с командой. Если враг далеко, пнёт к готовому союзнику.\nК башне автоматически пнёт только обычным Q. Для дальнего пинка выбери К башне.\nДля пинка к курсору удерживай Откидку.",
		esp_iv_auto = "Авто",
		esp_iv_ally = "К союзнику",
		esp_iv_tower = "К башне",
		esp_iv_cursor = "К курсору",
		esp_insec_use_aghs = "Похищение (F -> Q)",
		esp_insec_use_aghs_tip = "Разрешить F на врага для дальнего пинка в Комбо и Откидке.\nДля автовыбора нужна Q. Значок F в списке комбо отвечает только за взрыв камня.",
		esp_insec_use_blink = "Blink для откидки",
		esp_insec_use_blink_tip = "Личное разрешение Blink для откидки независимо от метки комбо. Нужны включённые предметы, готовая Q и мана.",
		esp_insec_silence_after = "Сайленс после пинка",
		esp_insec_silence_after_tip = "Даёт E вдогонку после откидки, чтобы AM/Void/QoP\nне сбежали из-под башни или команды.",
		esp_insec_protect_ranged = "Беречь стрелков",
		esp_insec_protect_ranged_tip = "Класть мили-врагов в 320-500 ед. перед хрупким рендж-кором,\nа не вплотную ему в лицо.",
		esp_insec_ally_prio = "К кому",
		esp_insec_ally_prio_tip = "Выбор союзника для пинка. Для режима Выделенный сначала выдели союзника, затем наведи курсор на врага.",
		esp_ia_auto = "Авто",
		esp_ia_core = "Керри",
		esp_ia_closest = "Ближайший",
		esp_ia_selected = "Выделенный",

		esp_save_auto = "Авто-сейв союзников",
		esp_save_auto_tip = "Без зажатых клавиш E проверяет хук, долгий стан, хекс, провокацию и опасные зоны. Тянет, если хватает дальности и у тебя безопаснее. Шард увеличивает дальность. В комбо удерживай Сейв.",
		esp_save_blink = "Blink для сейва",
		esp_save_blink_tip = "Только при удержании Сейва. Если помочь с места не выходит, ищет точку для Q или F. Учитывает настройки предметов.",
		esp_save_roll = "Перекат W для сейва",
		esp_save_roll_tip = "Только при удержании Сейва. Сбивает каст или сближается для спасения. Обходит известные зоны Хроносферы и Black Hole.",
		esp_save_allow_q = "Сейв пинком Q",
		esp_save_allow_q_tip = "Во время Дуэли спасает союзника пинком Q. Если цель рядом, Q в приоритете. Притяжение E во время Дуэли недоступно.",
		esp_save_allow_aghs = "Сейв Аганимом (F)",
		esp_save_allow_aghs_tip = "Разрешает защиту через F. После превращения отдельно проверяет, нужен ли вынос через Q или E.",
		esp_escape_kick_blocker = "Отпинывать бодиблокера",
		esp_escape_kick_blocker_tip = "Перед откатом на W пинает Q врага, мешающего на траектории.",
		esp_escape_dir = "Побег",
		esp_escape_dir_tip = "Направление побега. К курсору следит за мышью, К фонтану ведёт в сторону своей базы. Путь может отклониться от препятствия.",
		esp_ed_cursor = "К курсору",
		esp_ed_base = "К фонтану",
esp_escape_items = "Предметы побега",
esp_escape_items_tip = "При удержании Побега применяются на себя под угрозой. Форс и Пика ждут разворота, Wind Waker летит по выбранному направлению. Eul оставлен на крайний случай. Shadow Blade и Silver Edge скрывают при отходе, Phase Boots ускоряют. Ghost по летящей атаке включается отдельно.",
esp_escape_eul_hp = "Eul до, % HP",
esp_escape_eul_hp_tip = "Только при угрозе, если остальные выходы не сработали. Для ожидания Blink нужна безопасная точка и готовность к приземлению.",
esp_hud_escape_only = "Только побег",
esp_hud_escape_lk = "Побег и сбитие Линки",
esp_hud_escape_combo = "Комбо и побег",
esp_hud_escape_all = "Комбо, побег и сбитие Линки",
		esp_timed_stasis = "Тайминг Eul / Banish / TP",
		esp_timed_stasis_tip = "Выбирает момент W или E к подтверждённому выходу врага из стазиса, возрождению или телепорту. Не входит по неизвестному событию.",
		esp_auto_interrupt = "Прерывать заклинания",
		esp_auto_interrupt_tip = "Прерывает заклинания через E, разрешённые предметы или W. При Сейве выбирает врага, который держит союзника. Против Pulverize может пнуть врага через Q. Пока срабатывает авто-E при захвате, последняя команда движения по земле может подождать до 0,3 с. Стоп отменяет её.",

		esp_draw_enable = "Включить визуалы",
		esp_draw_enable_tip = "Общий переключатель мировых меток и HUD.",
		esp_hud_style = "Стиль HUD",
		esp_hud_style_tip = "Стиль панелей с живой синхронизацией темы Menu.Style().",
		esp_hs_minimal = "Минимализм",
		esp_hs_classic = "Классика",
		esp_hs_glow = "Свечение",
		esp_hs_arcane = "Аркана",
		esp_target_marker = "Метка цели",
		esp_target_marker_tip = "Золотая стрелка над выбранным врагом. Голубая над союзником при сейве.",
		esp_draw_insec_arrow = "Куда летит цель Q",
		esp_draw_insec_arrow_tip = "Показывает планируемое направление и точку приземления пинка.",
		esp_draw_e_ranges = "Двойные круги E",
		esp_draw_e_ranges_tip = "Показывает дальность притягивания камня (1000-1300)\nи более короткую дальность союзника (550-700, +50% Шард).",
		esp_draw_keybinds = "Панель биндов",
		esp_draw_keybinds_tip = "Показывает только назначенные клавиши и остаток камней. Белый означает свободный запас, янтарный означает резерв, красный означает ноль.",
		esp_hide_under_menu = "Скрывать под меню",
		esp_hide_under_menu_tip = "Прячет оверлеи и метки, пока открыто меню Umbrella.",

		esp_inv_badges = "Метки предметов",
		esp_inv_badges_tip = "Отпусти ЛКМ на метке, чтобы переключить все выбранные роли. С защитой нужен Ctrl. ЩИТ означает только сбитие Линки. Наведи на красную черту, чтобы узнать причину блокировки.",
		esp_inv_badge_ctrl = "Ctrl + ЛКМ на метке",
		esp_inv_badge_ctrl_tip = "Для смены разрешения на метке нужен Ctrl. Перемещение панели настраивается отдельно.",

		esp_badge_on = "ВКЛ",
		esp_badge_off = "ВЫКЛ",
		esp_kb_hdr = "Earth Spirit Pro",
		esp_kb_combo = "Комбо",
		esp_kb_insec = "Откидка",
		esp_kb_save = "Сейв",
		esp_kb_escape = "Побег",
		esp_kb_stones = "Камни %d",
		esp_e_range_mode = "Круги E",
		esp_e_range_mode_tip = "Голубая линия показывает дальность E для союзника, янтарный пунктир для камня. Авто показывает союзника при Сейве и камень при Комбо или Размене.",
		esp_e_range_off = "Выкл",
		esp_e_range_auto = "Авто",
		esp_e_range_both = "Оба",
		esp_e_range_stone = "Камень",
		esp_e_range_ally = "Союзник",
		esp_hud_drag_mode = "Сдвиг HUD",
		esp_hud_drag_mode_tip = "Панель закреплена. Выбери способ, зажми кнопки на панели и перетащи её. Новая позиция сохранится при отпускании.",
		esp_hud_drag_lock = "Выкл",
		esp_hud_drag_ctrl = "Ctrl + ЛКМ",
		esp_hud_drag_plain = "ЛКМ",
		esp_kb_reserve = "Резерв",
		esp_kb_short = "ES",
		esp_two_keys = "Автовыбор в комбо",
		esp_two_keys_tip = "Удерживай Комбо на враге для входа, размена или пинка к союзнику либо под башню. Для сейва начни на союзнике в опасности. Ручные клавиши важнее.",
		esp_vis_fountain = "ФОНТАН",
		esp_vis_tower = "ВЫШКА",
		esp_vis_ally = "СОЮЗНИК",
		esp_vis_cursor = "КУРСОР",
		esp_vis_aghs_tag = "АГАНИМ 2000",
		esp_ring_stone = "E Камень",
		esp_ring_ally = "E Союзник",
		esp_ring_ally_shard = "E Союзник (Шард)",

		esp_nt_ash_legion_shield = "Физический щит в ближнем бою.",
		esp_nt_kobold_cup = "Ускорение передвижения для погони или отхода.",
		esp_nt_pogo_stick = "Короткий прыжок для сокращения дистанции или через препятствия.",
		esp_nt_polliwog_charm = "Восстановление здоровья раненому Earth Spirit.",
		esp_nt_seeds_of_serenity = "Ставит лечебную область под героем.",
		esp_nt_brick = "Направленный урон по врагу или его щиту.",
		esp_nt_crippling_crossbow = "Замедление цели и срез лечения.",
		esp_nt_jidi_pollen_bag = "Периодический урон и срез лечения рядом.",
		esp_nt_mana_draught = "Восстановление маны перед входом (сбивается уроном).",
		esp_nt_metamorphic_mandible = "Доп. скорость передвижения ценой брони.",
		esp_nt_psychic_headband = "Отталкивает врага для сейва или позиции.",
		esp_nt_idol_of_screeauk = "Уклонение и сопротивление замедлению в бою.",
		esp_nt_demonicon = "Призывает бойцов рядом с врагом.",
		esp_nt_fallen_sky = "Дальний прыжок с метеором и станом в контроль.",
		esp_nt_flicker = "Короткий защитный скачок и развеивание.",
		esp_nt_heavy_blade = "Witchbane: снимает бафф с врага или корни с себя.",
		esp_nt_minotaur_horn = "Иммунитет к эффектам при влёте.",
		esp_nt_riftshadow_prism = "Создаёт иллюзию при достаточном здоровье.",

		esp_upd_mode = "Режим",
		esp_upd_mode_tip = "Спрашивать: показывает карточку с изменениями и выбором.\nАвто: ставит сам в главном меню.\nВыкл: только вручную.",
		esp_upd_m_ask = "Спрашивать",
		esp_upd_m_auto = "Авто",
		esp_upd_m_off = "Выкл",
		esp_upd_status_lbl = "v1.0.1",
		esp_upd_check = "Проверить / Обновить",
		esp_upd_check_tip = "Проверить новую версию на GitHub и открыть карточку обновления.",
		esp_upd_changelog = "Что нового",
		esp_upd_changelog_tip = "Открыть краткий список изменений текущей или новой версии.",
		esp_upd_reload = "Перезагрузить скрипты",
		esp_upd_reload_tip = "Сразу перезагрузить скрипты Umbrella для применения обновления.",
		esp_upd_st_idle = "%s (последняя)",
		esp_upd_st_checking = "%s (проверка...)",
		esp_upd_st_downloading = "Скачивание %s...",
		esp_upd_st_avail = "Доступна %s",
		esp_upd_st_ready = "Готова %s (релоад)",
		esp_upd_st_err = "%s (нет ответа)",
		esp_upd_st_nowrite = "%s (ошибка записи)",
		esp_upd_st_off = "%s (авто выкл)",
		esp_upd_st_dup = "%s (дубликаты: %d)",
		esp_upd_card_title = "Earth Spirit Pro",
		esp_upd_card_sub_avail = "Доступно обновление",
		esp_upd_card_sub_done = "Установлено",
		esp_upd_card_sub_cur = "Что нового",
		esp_upd_card_dl = "Скачиваем обновление...",
		esp_upd_card_ready = "Обновление готово. Перезагрузите скрипты.",
		esp_upd_card_fallback = "Улучшения стабильности и мелкие исправления.",
		esp_upd_btn_update = "Обновить",
		esp_upd_btn_later = "Позже",
		esp_upd_btn_skip = "Пропустить",
		esp_upd_btn_reload = "Перезагрузить",
		esp_upd_btn_ok = "Понятно",
		esp_upd_toast_ready = "[Earth Spirit Pro] Обновлён до %s! Перезагрузка...",
		esp_upd_toast_ready_manual = "[Earth Spirit Pro] Обновлён до %s! Нажмите Перезагрузить.",
		esp_upd_toast_avail = "[Earth Spirit Pro] Доступна новая версия %s",
		esp_upd_toast_latest = "[Earth Spirit Pro] У вас уже последняя версия (%s)",
		esp_upd_toast_dedup = "[Earth Spirit Pro] Удалены дубликаты скрипта (%d шт.), оставлен %s.",
		esp_upd_toast_dedup_lock = "[Earth Spirit Pro] Сохранены отличающиеся, непроверенные или занятые копии (%d шт.). Сравните их вручную.",
	},
})

local UI = localization.WrapLibrary(Menu)
local L = localization.Get

local K = {
	EMPTY_HEROES = {},
	HERO_NAME = "npc_dota_hero_earth_spirit",
	HERO_ID = 107,
	HERO_ICON = "panorama/images/heroes/icons/npc_dota_hero_earth_spirit_png.vtex_c",
	TAB_NAME = "Earth Spirit Pro",
	SCRIPT_TITLE = "Earth Spirit Pro",
	DB_KEY = "earth_spirit_pro",
	FINGERPRINT_KEY = "esp_grp_hero",
	VERSION = "v1.3.0",
	ORDER_TAG = "esp_pro",
	MAG_REFRESH_BASE = 0.65,
	STONE_LOCK_SEC = 0.18,
	STONE_PENDING_TTL = 0.28,
	CAST_NO_TARGET_MIN_GAP = 0.04,
	ROLL_DEFAULT_DELAY = 0.60,
	ROLL_DEFAULT_RADIUS = 160,
	ROLL_DEFAULT_SPEED = 1000,
	ROLL_DEFAULT_ROCK_SPEED = 1600,
	ROLL_DEFAULT_DIST = 800,
	ROLL_DEFAULT_ROCK_MULT = 2,
	Q_DEFAULT_SEARCH_AOE = 200,
	Q_DEFAULT_RADIUS = 180,
	Q_DEFAULT_SPEED = 900,
	Q_DEFAULT_ROCK_DIST = 2000,
	E_DEFAULT_SPEED = 900,
	E_DEFAULT_RADIUS = 180,
	E_DEFAULT_CP = 0.10,
	UPD_FILE = "earth_spirit_pro.lua",
	UPD_MIN_BYTES = 10000,
	UPD_CHECK_SEC = 1800,
	UPD_MIRRORS = {
		{ name = "GitHub Raw", base = "https://raw.githubusercontent.com/Paradox-IQ/better-earth-spirit/", bust = true },
		{ name = "jsDelivr GCore", base = "https://gcore.jsdelivr.net/gh/Paradox-IQ/better-earth-spirit@", bust = false },
		{ name = "jsDelivr Fastly", base = "https://fastly.jsdelivr.net/gh/Paradox-IQ/better-earth-spirit@", bust = false },
		{ name = "jsDelivr CDN", base = "https://cdn.jsdelivr.net/gh/Paradox-IQ/better-earth-spirit@", bust = false },
	},
	UPD_VER_SOURCES = {
		{ name = "GitHub Raw", url = "https://raw.githubusercontent.com/Paradox-IQ/better-earth-spirit/main/version.txt", kind = "text", bust = true, fresh = true },
		{ name = "jsDelivr API", url = "https://data.jsdelivr.com/v1/packages/gh/Paradox-IQ/better-earth-spirit/resolved", kind = "jsdelivr", bust = true, fresh = true },
		{ name = "GitHub API", url = "https://api.github.com/repos/Paradox-IQ/better-earth-spirit/releases/latest", kind = "gh_release", bust = false, fresh = true },
		{ name = "jsDelivr Fastly", url = "https://fastly.jsdelivr.net/gh/Paradox-IQ/better-earth-spirit@latest/version.txt", kind = "text", bust = false, fresh = false },
		{ name = "jsDelivr CDN", url = "https://cdn.jsdelivr.net/gh/Paradox-IQ/better-earth-spirit@latest/version.txt", kind = "text", bust = false, fresh = false },
		{ name = "jsDelivr GCore", url = "https://gcore.jsdelivr.net/gh/Paradox-IQ/better-earth-spirit@latest/version.txt", kind = "text", bust = false, fresh = false },
	},
	CHANGELOG = {
		ru = {
			"Добавлен выбор Стиль игры в Настройках комбо (Агрессивный по умолчанию, Адаптивный, Осторожный): управляет резервом камней, осторожностью входа, бюджетом маны и дальностью погони без замедления старта",
			"Ускорен старт комбо и переходы между кастами: досрочное снятие ожидания после подтверждения Q/E/R и предметов, уступка серийных анонимных кликов движения в зажатом комбо с сохранением защиты Dodger/Synergy, ожидание реального камня после D и диагностика combo_start / combo_w_start",
			"Улучшены траектория переката W и фокус Magnetize (R): точный порядок первого контакта, смещённый луч и безопасный боковой шаг в обход блокера, а R и AoE-предметы теперь ждут попадания основной цели в радиус",
			"Расширена поддержка предметов 7.42 (35 боевых, 18 нейтральных, 9 побега): добавлены Abyssal Blade (с контролем BKB/прерываний и защитой от двойного стана), Diffusal Blade, Harpoon (выкл по умолчанию), Phase Boots, Disperser для погони, а в Побег добавлены Shadow Blade, Silver Edge, Phase Boots и опциональный Ghost Scepter",
			"Доработаны сейв в Дуэли и Побег: подбор альтернативных углов Q, пинок дуэлянта от союзника и допуск 200 для Сначала F без Аганима; в Побеге улучшены трекинг урона и снарядов, перезажатие Wind Waker и боковой обход камня под Q",
			"По итогам аудита исправлены приоритет и соблюдение настроек прерываний для Abyssal Blade, активация Phase Boots в Побеге при низком HP, экономия Wind Waker на высоком HP при одиночной тычке, распознавание ближнего боя после смены формы и статус отключённой Линки в HUD",
		},
		en = {
			"Added Play style selector in Combo Settings (Aggressive default, Adaptive, Cautious): tunes stone reserve, entry caution, mana budgeting, and chase range without adding input delay",
			"Faster combo startup and transitions: early wait release upon confirmed Q/E/R and item casts, quick yield for anonymous unknown movement bursts while preserving Dodger/Synergy protection, pending-stone waits after D, and combo_start / combo_w_start diagnostics",
			"Upgraded W trajectory and Magnetize (R) focus: exact first-contact ordering, offset roll rays, and safe sidesteps around blockers, while R and AoE items wait for the locked target to enter radius",
			"Expanded Patch 7.42 item support (35 combat, 18 neutral, 9 escape): added Abyssal Blade (BKB-piercing/interrupt logic and anti-overlap control guard), Diffusal Blade, Harpoon (off by default), Phase Boots, chase Disperser, plus Escape Shadow Blade, Silver Edge, Phase Boots, and optional Ghost Scepter",
			"Improved Duel saves and Escape: alternate Q angles, enemy duelist kicks, and 200u F first cursor tolerance without Scepter; upgraded Escape damage/projectile tracking, Wind Waker re-press steering, and sidestep Q around stones",
			"Audit fixes: respected interrupt toggles and priority pricing for Abyssal Blade, added low-HP Phase Boots fallback in Escape, prevented high-HP Wind Waker waste on stray shots, fixed melee form-switcher threat detection, and fixed disabled-Linken HUD status on multi-role slots",
		},
	},
	CHANGELOG_HISTORY = {
		{
			ver = "v1.3.0",
			ru = {
				"Добавлен выбор Стиль игры в Настройках комбо (Агрессивный по умолчанию, Адаптивный, Осторожный): управляет резервом камней, осторожностью входа, бюджетом маны и дальностью погони без замедления старта",
				"Ускорен старт комбо и переходы между кастами: досрочное снятие ожидания после подтверждения Q/E/R и предметов, уступка серийных анонимных кликов движения в зажатом комбо с сохранением защиты Dodger/Synergy, ожидание реального камня после D и диагностика combo_start / combo_w_start",
				"Улучшены траектория переката W и фокус Magnetize (R): точный порядок первого контакта, смещённый луч и безопасный боковой шаг в обход блокера, а R и AoE-предметы теперь ждут попадания основной цели в радиус",
				"Расширена поддержка предметов 7.42 (35 боевых, 18 нейтральных, 9 побега): добавлены Abyssal Blade (с контролем BKB/прерываний и защитой от двойного стана), Diffusal Blade, Harpoon (выкл по умолчанию), Phase Boots, Disperser для погони, а в Побег добавлены Shadow Blade, Silver Edge, Phase Boots и опциональный Ghost Scepter",
				"Доработаны сейв в Дуэли и Побег: подбор альтернативных углов Q, пинок дуэлянта от союзника и допуск 200 для Сначала F без Аганима; в Побеге улучшены трекинг урона и снарядов, перезажатие Wind Waker и боковой обход камня под Q",
				"По итогам аудита исправлены приоритет и соблюдение настроек прерываний для Abyssal Blade, активация Phase Boots в Побеге при низком HP, экономия Wind Waker на высоком HP при одиночной тычке, распознавание ближнего боя после смены формы и статус отключённой Линки в HUD",
			},
			en = {
				"Added Play style selector in Combo Settings (Aggressive default, Adaptive, Cautious): tunes stone reserve, entry caution, mana budgeting, and chase range without adding input delay",
				"Faster combo startup and transitions: early wait release upon confirmed Q/E/R and item casts, quick yield for anonymous unknown movement bursts while preserving Dodger/Synergy protection, pending-stone waits after D, and combo_start / combo_w_start diagnostics",
				"Upgraded W trajectory and Magnetize (R) focus: exact first-contact ordering, offset roll rays, and safe sidesteps around blockers, while R and AoE items wait for the locked target to enter radius",
				"Expanded Patch 7.42 item support (35 combat, 18 neutral, 9 escape): added Abyssal Blade (BKB-piercing/interrupt logic and anti-overlap control guard), Diffusal Blade, Harpoon (off by default), Phase Boots, chase Disperser, plus Escape Shadow Blade, Silver Edge, Phase Boots, and optional Ghost Scepter",
				"Improved Duel saves and Escape: alternate Q angles, enemy duelist kicks, and 200u F first cursor tolerance without Scepter; upgraded Escape damage/projectile tracking, Wind Waker re-press steering, and sidestep Q around stones",
				"Audit fixes: respected interrupt toggles and priority pricing for Abyssal Blade, added low-HP Phase Boots fallback in Escape, prevented high-HP Wind Waker waste on stray shots, fixed melee form-switcher threat detection, and fixed disabled-Linken HUD status on multi-role slots",
			},
		},
		{
			ver = "v1.2.1",
			ru = {
				"Добавлена настройка Ручной W в Помощнике ручных кастов (по умолчанию Выкл; доступны По клику и Всегда с D): в режиме По клику выбирает ближайшую дальность 800/1600 (или 950/1900 с талантом), бережёт заряд на середине и усиливает перекат ради врага в точке клика",
				"При включённом Ручном W исправлены пропуски авто-камня при неизвестном теге приказа, задержке разворота, высоком пинге и без свежего события клавиши; обычный клик движения после старта переката не сбивает постановку D",
				"Переиспользование камней и защита от двойной траты D работают на всей базовой дистанции переката, включая связки D -> W и ручной или внешний D во время замаха",
				"Точка авто-камня использует актуальное смещение rolling_offset_distance (150) от фактического старта W, а повторная попытка после занятого D учитывает пинг и не тратит заряд позади валуна",
				"По итогам аудита убрана блокировка Побега, Комбо и автосейва при отменённом атакой или заблокированном корнями/сайленсом неподтверждённом ручном W, а также сброс отмены Stop при выключенном или неготовом ручном W",
			},
			en = {
				"Added Manual W mode under Manual Cast Assist (Off by default; supports By click and Always D): By click picks the closer roll distance 800/1600 (or 950/1900 with the range talent), saves a charge on ties, and boosts for a reachable enemy at the click",
				"When Manual W is enabled, fixed missed auto-stone drops with unknown order tags, delayed turns, high ping, or stale key timestamps; normal movement clicks after roll windup starts no longer cancel D",
				"Stone reuse and anti-double-spend now cover the full base roll distance, including quick D -> W sequences and manual or external D casts during windup",
				"Auto-stone placement uses live rolling_offset_distance (150) from the actual W start position, and d_busy retries respect outgoing ping so a late stone is never wasted behind a launched boulder",
				"Audit fixes: prevented unconfirmed manual W from blocking Escape, Combo, or Auto-Save after attack-cancel, root, or silence, validated other_d readiness, and stopped disabled or unready manual W presses from clearing Stop cancellation",
			},
		},
		{
			ver = "v1.2.0",
			ru = {
				"Добавлена настройка Цель комбо (Фиксация по умолчанию): выбранный враг удерживается на время комбо даже при отводе курсора и краткой потере обзора до 0.6с, а после авторазмена доступен безопасный пеший подход",
				"Добавлена настройка Ручной сейв (Авто, Сначала F, Только F) для отдельной клавиши Сейва с защитой статуи от лишнего перемещения и повторной оценкой посадки после F",
				"Умный перекат W после Blink: бережёт W в упор, но применяет его для прерывания, погони, продолжения контроля, защиты атакуемого союзника или добивания с учётом силы, резистов, барьеров и приоритета более быстрой тычки",
				"Улучшен автосейв под Hex и станами: раздельное определение Hex и стана, учёт входящих атак и резкой потери HP и запасной сейв через F с места при недоступной безопасной E",
				"Обновлён HUD и диагностика: в строке статуса отображаются точные причины ожидания, скрытая цель и повод применения W",
				"По итогам аудита исправлены блокировка Сейва при коротком стане в режиме Сначала F, продолжение сейва в Авто при сохраняющейся угрозе, ручной вынос статуи после фонового F, учёт замедления атаки / уклонения / Mana Shield / Borrowed Time / Enrage при добивании W",
			},
			en = {
				"Added Combo Target mode (Hold by default): locks onto the first enemy across cursor motion and brief 0.6s fog loss, plus safe on-foot approach after automatic Trade",
				"Added Manual Save mode (Auto, F first, F only) for the dedicated Save key with per-ally statue protection and landing reevaluation after F",
				"Smarter post-Blink W: saves W at close range unless needed to interrupt, chase, chain control, protect a focused ally, or finish with STR/barrier/resist math and faster lethal right-click priority",
				"Improved Hex and stun auto-save: separates Hex and stun flags/durations, tracks incoming attacks and burst HP loss, and adds stationary F fallback when safe E is unavailable",
				"Upgraded HUD and trace diagnostics: displays wait reasons, hidden lock status, and W trigger causes directly in the compact status line",
				"Audit fixes: prevented short-stun Save lockout in F first, allowed Auto Save continuation under ongoing danger and manual extraction after background F, and hardened finish math against attack slows, evasion/blind, Mana Shield, Borrowed Time, and Enrage",
			},
		},
		{
			ver = "v1.1.0",
			ru = {
				"Умный сейв от Meat Hook (включая украденный): мгновенная реакция на хук, прогноз вытягивания с учётом пинга и скорости и отмена E, если цель ушла за дальность",
				"Расширенный автосейв через E: спасение из долгих станов и хексов, провокаций (Axe, Huskar) и опасных вражеских зон (Static Storm, Smoke Screen, Midnight Pulse, Acid Spray, Nethertoxin, Firestorm, Freezing Field, аура Doom) с защитой от сдвига при Rupture / Cursed Crown / Winter's Curse",
				"Улучшен сейв в Duel и захватах (Dismember, Pulverize, Fiend's Grip, Shackles): приоритет Q и Aghs F в Дуэли, запрет E на дуэлянта, добавлены настройки Blink для сейва и Перекат W для сейва",
				"Надёжное прерывание захватов в движении: асинхронный D -> E по подтверждённому камню без лишних W/Q вдогонку и мягкий возврат клика движения после замаха E",
				"Усилена защита от лишнего W после Blink (включая ручной Blink): сдерживание переката сохраняется при повторном нажатии Комбо, пока та же цель рядом",
				"Уточнён расчёт дальности E с Aghanim's Shard, исправлен сброс надзора сейва от Power Treads и неигровых приказов, а также фолбэк на Q/F/подход при ручном Сейве",
			},
			en = {
				"Smart Meat Hook rescue (including stolen Hook): immediate hook trigger, speed/ping projection, and active E cancel when a missed hook leaves range",
				"Expanded E auto-save: extracts allies from long stuns/hexes, taunts (Axe, Huskar), and active hostile fields (Static Storm, Smoke Screen, Midnight Pulse, Acid Spray, Nethertoxin, Firestorm, Freezing Field, Doom aura) while blocking unsafe moves under Rupture / Cursed Crown / Winter's Curse",
				"Improved Duel and channel-grab saves (Dismember, Pulverize, Fiend's Grip, Shackles): Q and Aghs F priority in Duel, strict E block on duelists, plus new Blink to save and Roll to save toggles",
				"Reliable channel interrupts while moving: confirmed-stone async D -> E without wasted follow-up W/Q and smooth ground-move resume after E windup",
				"Stronger post-Blink W restraint (including manual Blink): persists across Combo re-presses while the same target stays close",
				"Refined Aghanim's Shard E range math, protected save watch and queued ground move from Power Treads / non-action orders, and enabled manual Save Q/F/approach fallbacks when E is unavailable",
			},
		},
		{
			ver = "v1.0.2",
			ru = {
				"Исправлена ошибка записи автообновления на Windows: безопасная замена файла с откатом при сбое",
				"Исправлена блокировка обновлений из-за оставшегося старого .backup собственного скрипта (чужие файлы по-прежнему защищены)",
				"Добавлено уточнение причины в debug.log при отказе записи обновления",
			},
			en = {
				"Fixed Windows auto-updater write error using safe swap-rename with automatic rollback",
				"Allowed safely refreshing a stale own-script .backup file while keeping foreign files protected",
				"Added explicit failure stage logging to debug.log if an update write ever fails",
			},
		},
		{
			ver = "v1.0.1",
			ru = {
				"В Авто Комбо оставляет врага рядом с командой и предпочитает доступный перекат входу через Blink",
				"Пинок к союзнику учитывает дальность Q и Аганима. Авто больше не тратит F ради башни",
				"Переработано меню Настройки предметов в стиле оригинальной Umbrella: 4 аккуратных раздела (Использование предметов, Командные предметы, Условия предметов, Сбитие Линки)",
				"Боевые и нейтральные предметы 7.42 разложены по 5 раскрытым категориям (Важные, Полу-важные, Другие, Дополнительные, Нейтральные) с синхронизацией меток инвентаря",
				"Добавлены настройки командных предметов (Pipe, Crimson Guard, Mekansm / Guardian Greaves, Boots of Bearing, Shiva's Guard) и порог HP для Blade Mail",
				"Добавлена поддержка Mekansm, Guardian Greaves (включая снятие корней при побеге) и Boots of Bearing",
			},
			en = {
				"Auto keeps targets near teammates and favors a clear Roll over Blink when allies are close",
				"Combo compares regular and Scepter kicks to allies. Auto saves F when only a tower is available",
				"Redesigned Items Settings menu in native Umbrella style: 4 clean sections (Items Usage, Team Items, Items Conditions, Linken Breaker)",
				"Grouped Patch 7.42 combat and neutral items into 5 expanded categories (Important, Semi-important, Other, Additional, Neutral) synced with inventory badges",
				"Added Team Items thresholds (Pipe, Crimson Guard, Mekansm / Guardian Greaves, Boots of Bearing, Shiva's Guard) and Blade Mail HP slider",
				"Added support for Mekansm, Guardian Greaves (including root dispel during Escape) and Boots of Bearing",
			},
		},
		{
			ver = "v1.0.0",
			ru = {
				"Автовыбор в комбо на 2 кнопки и 5 отдельных режимов (Комбо, Побег, Откидка, Сейв, Размен)",
				"Адаптивное комбо: Cast Guard в 0.6с замахе W, цепочка контроля, экономия камня и защита от Blade Mail / Chrono / Black Hole",
				"Умная откидка и похищение (F -> Q на 2000 ед.), сейв союзников (E / Q / F) и сбитие ченнелингов",
				"Побег на одной кнопке с 5 предметами (Glimmer, Force, Pike, Wind Waker, Eul), отпиныванием блокера и Blink",
				"Предметы 7.42 и 18 нейтралок, мультирольные метки инвентаря, компактный и учебный HUD, разбор последней попытки",
				"Встроенное автообновление (6 источников проверки и 4 зеркала загрузки) с защитой от дубликатов",
			},
			en = {
				"2-key Auto-Select Combo plus 5 manual modes (Combo, Escape, Insec, Save, Trade)",
				"Adaptive combo: 0.6s W Cast Guard, chain CC, stone economy, Blade Mail and Chrono / Black Hole zone safety",
				"Smart Insec and Aghs kidnap (F -> Q 2000u), ally save (E / Q / F) and channel interrupts",
				"One-key Escape with 5 defensive items (Glimmer, Force, Pike, Wind Waker, Eul), bodyblocker kick and Blink",
				"Patch 7.42 items and 18 active neutrals, multi-role inventory badges, Compact/Training HUD and Last Attempt review",
				"Built-in auto-updater (6 version sources and 4 download mirrors) with duplicate file protection",
			},
		},
	},
	AB_Q = "earth_spirit_boulder_smash",
	AB_W = "earth_spirit_rolling_boulder",
	AB_E = "earth_spirit_geomagnetic_grip",
	AB_D = "earth_spirit_stone_caller",
	AB_F = "earth_spirit_petrify",
	AB_R = "earth_spirit_magnetize",
	STONE_UNIT = "npc_dota_earth_spirit_stone",
	ICON_Q = "panorama/images/spellicons/earth_spirit_boulder_smash_png.vtex_c",
	ICON_W = "panorama/images/spellicons/earth_spirit_rolling_boulder_png.vtex_c",
	ICON_E = "panorama/images/spellicons/earth_spirit_geomagnetic_grip_png.vtex_c",
	ICON_D = "panorama/images/spellicons/earth_spirit_stone_caller_png.vtex_c",
	ICON_F = "panorama/images/spellicons/earth_spirit_petrify_png.vtex_c",
	ICON_R = "panorama/images/spellicons/earth_spirit_magnetize_png.vtex_c",
	MOD_ROLL = "modifier_earth_spirit_rolling_boulder_caster",
	MOD_PETRIFY = "modifier_earthspirit_petrify",
	MOD_PETRIFY_ALT = "modifier_earth_spirit_petrify",
	MOD_MAGNETIZE = "modifier_earth_spirit_magnetize",
	SAVE_CONTROL = {
		modifier_earth_spirit_rolling_boulder_stun = true,
		modifier_magnataur_reverse_polarity_stun = true,
		modifier_windrunner_shackle_shot = true,
		modifier_tidehunter_ravage = true,
		modifier_earthshaker_fissure_stun = true,
		modifier_tiny_avalanche_stun = true,
		modifier_lion_impale = true,
		modifier_nyx_assassin_impale = true,
		modifier_jakiro_ice_path_stun = true,
		modifier_hoodwink_bushwhack_trap = true,
		modifier_puck_coil_break_stun = true,
		modifier_lion_voodoo = true,
		modifier_shadow_shaman_voodoo = true,
		modifier_medusa_stone_gaze_stone = true,
		modifier_monkey_king_boundless_strike_stun = true,
		modifier_dawnbreaker_solar_guardian_landing_stun = true,
		modifier_beastmaster_primal_roar = true,
	},
	SAVE_AREA = {
		modifier_disruptor_static_storm = "ground",
		modifier_disruptor_static_storm_mute = "ground",
		modifier_riki_smoke_screen = "ground",
		modifier_enigma_midnight_pulse_damage = "ground",
		modifier_alchemist_acid_spray = "ground",
		modifier_viper_nethertoxin = "ground",
		modifier_abyssal_underlord_firestorm_burn = "ground",
		modifier_crystal_maiden_freezing_field_slow = "hero",
		modifier_doom_bringer_doom_aura_enemy = "hero",
	},
	ALLY_PRIORITY_CC_MODS = {
		modifier_faceless_void_chronosphere_freeze = true,
		modifier_enigma_black_hole_pull = true,
		modifier_legion_commander_duel = true,
		modifier_batrider_flaming_lasso = true,
		modifier_bane_fiends_grip = true,
		modifier_pudge_dismember = true,
		modifier_primal_beast_pulverize = true,
		modifier_necrolyte_reapers_scythe = true,
		modifier_beastmaster_primal_roar = true,
		modifier_winter_wyvern_winters_curse = true,
		modifier_axe_berserkers_call = true,
		modifier_magnataur_reverse_polarity = true,
		modifier_mars_arena_of_blood = true,
		modifier_mars_arena_of_blood_leash = true,
		modifier_winter_wyvern_winters_curse_aura = true,
	},
	ROOT_LEASH_MODS = {
		modifier_medusa_gorgon_grasp_root = true,
		modifier_crystal_maiden_frostbite = true,
		modifier_slark_pounce_leash = true,
		modifier_puck_coiled = true,
		modifier_rod_of_atos_debuff = true,
		modifier_gungnir_debuff = true,
		modifier_abyssal_underlord_pit_of_malice_ensare = true,
		modifier_treant_overgrowth = true,
		modifier_meepo_earthbind = true,
		modifier_ember_spirit_searing_chains = true,
		modifier_naga_siren_ensnare = true,
		modifier_lone_druid_spirit_bear_entangle_effect = true,
		modifier_dark_willow_bramble_maze = true,
		modifier_oracle_fortunes_end_purge = true,
		modifier_grimstroke_soul_chain = true,
	},
	SILENCE_MODS = {
		modifier_orchid_malevolence_debuff = true,
		modifier_bloodthorn_debuff = true,
		modifier_earth_spirit_geomagnetic_grip_debuff = true,
		modifier_global_silence = true,
		modifier_drow_ranger_wave_of_silence = true,
		modifier_skywrath_mage_ancient_seal = true,
		modifier_disruptor_static_storm = true,
		modifier_night_stalker_crippling_fear = true,
		modifier_riki_smoke_screen = true,
		modifier_puck_waning_rift = true,
		modifier_death_prophet_silence = true,
		modifier_doom_bringer_doom = true,
		modifier_bloodseeker_blood_bath = true,
	},
	STASIS_MODS = {
		modifier_eul_cyclone = true,
		modifier_wind_waker = true,
		modifier_invoker_tornado = true,
		modifier_brewmaster_storm_cyclone = true,
		modifier_obsidian_destroyer_astral_imprisonment_prison = true,
		modifier_shadow_demon_disruption = true,
		modifier_puck_phase_shift = true,
		modifier_bane_nightmare_invulnerable = true,
		modifier_naga_siren_song_of_the_siren = true,
		modifier_earthspirit_petrify = true,
		modifier_earth_spirit_petrify = true,
	},
	INVULN_MODS = {
		modifier_juggernaut_omnislash = true,
		modifier_ember_spirit_sleight_of_fist_caster_invulnerability = true,
		modifier_phoenix_supernova_hiding = true,
		modifier_void_spirit_dissimilate_phase = true,
		modifier_riki_tricks_of_the_trade_phase = true,
		modifier_snapfire_gobble_up_belly = true,
		modifier_tusk_snowball_movement = true,
	},
	REFLECT_MODS = {
		modifier_item_lotus_orb_active = true,
		modifier_antimage_counterspell = true,
		modifier_antimage_counterspell_ally = true,
	},
	DAGON_NAMES = { "item_dagon_5", "item_dagon_4", "item_dagon_3", "item_dagon_2", "item_dagon" },
	COMBO_BLINK_CLOSE = 420,
	BLINK_NAMES = { "item_overwhelming_blink", "item_swift_blink", "item_arcane_blink", "item_blink" },
	ITEM_DEBUFF_MODS = {
		item_spirit_vessel = "modifier_item_spirit_vessel_damage",
		item_urn_of_shadows = "modifier_item_urn_damage",
		item_essence_distiller = "modifier_item_essence_distiller_damage",
		item_blood_grenade = "modifier_item_blood_grenade_debuff",
		item_veil_of_discord = "modifier_item_veil_of_discord_debuff",
		item_nullifier = "modifier_item_nullifier_mute",
		item_heavens_halberd = "modifier_heavens_halberd_debuff",
		item_skypiercer = "modifier_item_skypiercer_debuff",
		item_ethereal_blade = "modifier_item_ethereal_blade_ethereal",
		item_crippling_crossbow = "modifier_item_crippling_crossbow_debuff",
		item_jidi_pollen_bag = "modifier_item_jidi_pollen_bag_debuff",
	},
	PURGEABLE_ENEMY_BUFFS = {
		modifier_item_glimmer_cape_fade = true,
		modifier_ghost_state = true,
		modifier_item_ethereal_blade_ethereal = true,
		modifier_windrunner_windrun = true,
		modifier_necrolyte_sadist_active = true,
		modifier_pugna_decrepify = true,
		modifier_item_aeon_disk_buff = true,
		modifier_ursa_overpower = true,
		modifier_omniknight_guardian_angel = true,
		modifier_monkey_king_quadruple_tap_bonuses = true,
		modifier_abaddon_aphotic_shield = true,
		modifier_item_solar_crest_armor_addition = true,
		modifier_item_pavise_shield = true,
	},
	DOT_ITEM_IDS = { "item_spirit_vessel", "item_urn_of_shadows", "item_essence_distiller" },
	DISARM_ITEM_IDS = { "item_skypiercer", "item_heavens_halberd" },
	CHANNEL_STUN_IDS = { "item_starforge", "item_meteor_hammer" },
	EUL_ITEM_IDS = { "item_cyclone", "item_wind_waker" },
	SELF_CHANNEL_ITEMS = { "item_starforge", "item_meteor_hammer", "item_tpscroll" },
	REFLECT_SKIP_POP_IDS = {
		item_sheepstick = true,
		item_cyclone = true,
		item_wind_waker = true,
		item_abyssal_blade = true,
		item_ethereal_blade = true,
		item_nullifier = true,
		item_heavens_halberd = true,
		item_skypiercer = true,
		item_orchid = true,
		item_bloodthorn = true,
		item_rod_of_atos = true,
		item_dagon = true,
		item_harpoon = true,
		item_diffusal_blade = true,
		item_disperser = true,
		item_force_staff = true,
		item_hurricane_pike = true,
	},
	F_ENEMY_RANGE = 175,
	F_ALLY_STONE_RANGE = 500,
	F_AOE_RADIUS = 450,
	MAG_SPREAD_SAFE_R = 585,
	MAG_DURATION = 6.0,
	MAG_TALENT_SELF = "special_bonus_unique_earth_spirit_2",
	MOD_AEGIS_REINC = "modifier_aegis_reincarnation_debuff",
	MOD_TP = "modifier_teleporting",
	IGNORED_CHANNELS = {
		windrunner_powershot = true,
		monkey_king_primal_spring = true,
		keeper_of_the_light_illuminate = true,
		oracle_fortunes_end = true,
		lion_mana_drain = true,
		ringmaster_impalement = true,
		bex_shriek = true,
		hoodwink_sharpshooter = true,
	},
	AUTO_SAVE_CRITICAL_MODS = {
		modifier_enigma_black_hole_pull_scepter = true,
		modifier_necrolyte_reapers_scythe = true,
		modifier_enigma_black_hole_pull = true,
		modifier_faceless_void_chronosphere_freeze = true,
		modifier_legion_commander_duel = true,
		modifier_bane_fiends_grip = true,
		modifier_pudge_dismember = true,
		modifier_primal_beast_pulverize = true,
		modifier_batrider_flaming_lasso = true,
		modifier_winter_wyvern_winters_curse = true,
		modifier_winter_wyvern_winters_curse_aura = true,
	},
	FOUNTAIN_RADIANT = { x = -7150, y = -6650 },
	FOUNTAIN_DIRE = { x = 7050, y = 6500 },
	ESCAPE_HEROES = {
		npc_dota_hero_antimage = true,
		npc_dota_hero_queenofpain = true,
		npc_dota_hero_puck = true,
		npc_dota_hero_storm_spirit = true,
		npc_dota_hero_faceless_void = true,
		npc_dota_hero_slark = true,
		npc_dota_hero_life_stealer = true,
		npc_dota_hero_juggernaut = true,
		npc_dota_hero_ember_spirit = true,
		npc_dota_hero_void_spirit = true,
		npc_dota_hero_morphling = true,
		npc_dota_hero_riki = true,
		npc_dota_hero_weaver = true,
		npc_dota_hero_mirana = true,
		npc_dota_hero_phantom_assassin = true,
		npc_dota_hero_shredder = true,
		npc_dota_hero_phoenix = true,
		npc_dota_hero_sand_king = true,
		npc_dota_hero_kez = true,
	},
	SAVER_HEROES = {
		npc_dota_hero_oracle = true,
		npc_dota_hero_dazzle = true,
		npc_dota_hero_shadow_demon = true,
		npc_dota_hero_obsidian_destroyer = true,
		npc_dota_hero_vengefulspirit = true,
		npc_dota_hero_pugna = true,
		npc_dota_hero_omniknight = true,
		npc_dota_hero_abaddon = true,
		npc_dota_hero_tusk = true,
		npc_dota_hero_ringmaster = true,
	},
	MS_DEFAULTS = {
		abilities = {
			{ "earth_spirit_boulder_smash", "panorama/images/spellicons/earth_spirit_boulder_smash_png.vtex_c", true },
			{ "earth_spirit_rolling_boulder", "panorama/images/spellicons/earth_spirit_rolling_boulder_png.vtex_c", true },
			{ "earth_spirit_geomagnetic_grip", "panorama/images/spellicons/earth_spirit_geomagnetic_grip_png.vtex_c", true },
			{ "earth_spirit_magnetize", "panorama/images/spellicons/earth_spirit_magnetize_png.vtex_c", true },
			{ "earth_spirit_petrify", "panorama/images/spellicons/earth_spirit_petrify_png.vtex_c", true },
		},
		escape_items = {
			{ "item_glimmer_cape", "panorama/images/items/glimmer_cape_png.vtex_c", true },
			{ "item_force_staff", "panorama/images/items/force_staff_png.vtex_c", true },
			{ "item_hurricane_pike", "panorama/images/items/hurricane_pike_png.vtex_c", true },
			{ "item_wind_waker", "panorama/images/items/wind_waker_png.vtex_c", true },
			{ "item_cyclone", "panorama/images/items/cyclone_png.vtex_c", true },
			{ "item_invis_sword", "panorama/images/items/invis_sword_png.vtex_c", true },
			{ "item_silver_edge", "panorama/images/items/silver_edge_png.vtex_c", true },
			{ "item_phase_boots", "panorama/images/items/phase_boots_png.vtex_c", true },
			{ "item_ghost", "panorama/images/items/ghost_png.vtex_c", false },
		},
		items_important = {
			{ "item_black_king_bar", "panorama/images/items/black_king_bar_png.vtex_c", true },
			{ "item_blink", "panorama/images/items/blink_png.vtex_c", true },
			{ "item_sheepstick", "panorama/images/items/sheepstick_png.vtex_c", true },
			{ "item_bloodthorn", "panorama/images/items/bloodthorn_png.vtex_c", true },
			{ "item_orchid", "panorama/images/items/orchid_png.vtex_c", true },
			{ "item_nullifier", "panorama/images/items/nullifier_png.vtex_c", true },
			{ "item_rod_of_atos", "panorama/images/items/rod_of_atos_png.vtex_c", true },
			{ "item_gungir", "panorama/images/items/gungir_png.vtex_c", true },
			{ "item_abyssal_blade", "panorama/images/items/abyssal_blade_png.vtex_c", true },
		},
		items_semi = {
			{ "item_spirit_vessel", "panorama/images/items/spirit_vessel_png.vtex_c", true },
			{ "item_shivas_guard", "panorama/images/items/shivas_guard_png.vtex_c", true },
			{ "item_veil_of_discord", "panorama/images/items/veil_of_discord_png.vtex_c", true },
			{ "item_ethereal_blade", "panorama/images/items/ethereal_blade_png.vtex_c", true },
			{ "item_dagon", "panorama/images/items/dagon_png.vtex_c", true },
			{ "item_bloodstone", "panorama/images/items/bloodstone_png.vtex_c", true },
			{ "item_heavens_halberd", "panorama/images/items/heavens_halberd_png.vtex_c", true },
			{ "item_skypiercer", "panorama/images/items/skypiercer_png.vtex_c", true },
		},
		items_other = {
			{ "item_blade_mail", "panorama/images/items/blade_mail_png.vtex_c", true },
			{ "item_lotus_orb", "panorama/images/items/lotus_orb_png.vtex_c", false },
			{ "item_disperser", "panorama/images/items/disperser_png.vtex_c", false },
			{ "item_cyclone", "panorama/images/items/cyclone_png.vtex_c", false },
			{ "item_wind_waker", "panorama/images/items/wind_waker_png.vtex_c", false },
			{ "item_starforge", "panorama/images/items/starforge_png.vtex_c", false },
			{ "item_meteor_hammer", "panorama/images/items/meteor_hammer_png.vtex_c", false },
			{ "item_diffusal_blade", "panorama/images/items/diffusal_blade_png.vtex_c", true },
			{ "item_harpoon", "panorama/images/items/harpoon_png.vtex_c", false },
			{ "item_phase_boots", "panorama/images/items/phase_boots_png.vtex_c", true },
		},
		items_extra = {
			{ "item_urn_of_shadows", "panorama/images/items/urn_of_shadows_png.vtex_c", true },
			{ "item_essence_distiller", "panorama/images/items/essence_distiller_png.vtex_c", true },
			{ "item_blood_grenade", "panorama/images/items/blood_grenade_png.vtex_c", true },
			{ "item_pipe", "panorama/images/items/pipe_png.vtex_c", false },
			{ "item_crimson_guard", "panorama/images/items/crimson_guard_png.vtex_c", false },
			{ "item_guardian_greaves", "panorama/images/items/guardian_greaves_png.vtex_c", false },
			{ "item_mekansm", "panorama/images/items/mekansm_png.vtex_c", false },
			{ "item_boots_of_bearing", "panorama/images/items/boots_of_bearing_png.vtex_c", false },
		},
		combo_items = {},
		linken_items = {
			{ "item_force_staff", "panorama/images/items/force_staff_png.vtex_c", true },
			{ "item_hurricane_pike", "panorama/images/items/hurricane_pike_png.vtex_c", true },
			{ "item_cyclone", "panorama/images/items/cyclone_png.vtex_c", true },
			{ "item_rod_of_atos", "panorama/images/items/rod_of_atos_png.vtex_c", true },
			{ "item_diffusal_blade", "panorama/images/items/diffusal_blade_png.vtex_c", true },
			{ "item_disperser", "panorama/images/items/disperser_png.vtex_c", true },
			{ "item_harpoon", "panorama/images/items/harpoon_png.vtex_c", true },
			{ "item_orchid", "panorama/images/items/orchid_png.vtex_c", true },
			{ "item_bloodthorn", "panorama/images/items/bloodthorn_png.vtex_c", true },
			{ "item_heavens_halberd", "panorama/images/items/heavens_halberd_png.vtex_c", false },
			{ "item_skypiercer", "panorama/images/items/skypiercer_png.vtex_c", false },
			{ "item_nullifier", "panorama/images/items/nullifier_png.vtex_c", false },
			{ "item_ethereal_blade", "panorama/images/items/ethereal_blade_png.vtex_c", false },
			{ "item_dagon", "panorama/images/items/dagon_png.vtex_c", false },
			{ "item_sheepstick", "panorama/images/items/sheepstick_png.vtex_c", false },
			{ "item_wind_waker", "panorama/images/items/wind_waker_png.vtex_c", false },
			{ "item_abyssal_blade", "panorama/images/items/abyssal_blade_png.vtex_c", false },
		},
		neutral_items = {
			{ "item_ash_legion_shield", "panorama/images/items/ash_legion_shield_png.vtex_c", true },
			{ "item_kobold_cup", "panorama/images/items/kobold_cup_png.vtex_c", true },
			{ "item_pogo_stick", "panorama/images/items/pogo_stick_png.vtex_c", false },
			{ "item_polliwog_charm", "panorama/images/items/polliwog_charm_png.vtex_c", true },
			{ "item_seeds_of_serenity", "panorama/images/items/seeds_of_serenity_png.vtex_c", true },
			{ "item_brick", "panorama/images/items/brick_png.vtex_c", true },
			{ "item_crippling_crossbow", "panorama/images/items/crippling_crossbow_png.vtex_c", true },
			{ "item_jidi_pollen_bag", "panorama/images/items/jidi_pollen_bag_png.vtex_c", true },
			{ "item_mana_draught", "panorama/images/items/mana_draught_png.vtex_c", true },
			{ "item_metamorphic_mandible", "panorama/images/items/metamorphic_mandible_png.vtex_c", false },
			{ "item_psychic_headband", "panorama/images/items/psychic_headband_png.vtex_c", true },
			{ "item_idol_of_screeauk", "panorama/images/items/idol_of_screeauk_png.vtex_c", true },
			{ "item_demonicon", "panorama/images/items/demonicon_png.vtex_c", true },
			{ "item_fallen_sky", "panorama/images/items/fallen_sky_png.vtex_c", false },
			{ "item_flicker", "panorama/images/items/flicker_png.vtex_c", false },
			{ "item_heavy_blade", "panorama/images/items/heavy_blade_png.vtex_c", true },
			{ "item_minotaur_horn", "panorama/images/items/minotaur_horn_png.vtex_c", true },
			{ "item_riftshadow_prism", "panorama/images/items/riftshadow_prism_png.vtex_c", false },
		},
	},
	PRESET_FIELDS = {
		"combo_mode",
		"stone_reserve",
		"stone_burst_f",
		"chain_cc",
		"single_stone_eco",
		"roll_cast_guard",
		"roll_late_stone",
		"cross_silence",
		"mag_mode",
		"mag_skip_bkb",
		"mag_spread_group",
		"insec_vector",
		"insec_use_aghs",
		"insec_use_blink",
		"insec_silence_after",
		"insec_protect_ranged",
		"save_auto",
		"save_allow_q",
		"save_allow_aghs",
		"escape_kick_blocker",
	},
	ROLE_PRESETS = {
		[0] = {
			combo_mode = 0,
			stone_reserve = 1,
			stone_burst_f = true,
			chain_cc = true,
			single_stone_eco = true,
			roll_cast_guard = true,
			roll_late_stone = true,
			cross_silence = true,
			mag_mode = 0,
			mag_skip_bkb = true,
			mag_spread_group = true,
			insec_vector = 0,
			insec_use_aghs = true,
			insec_use_blink = true,
			insec_silence_after = true,
			insec_protect_ranged = true,
			save_auto = false,
			save_allow_q = true,
			save_allow_aghs = true,
			escape_kick_blocker = true,
		},
		[1] = {
			combo_mode = 2,
			stone_reserve = 0,
			stone_burst_f = true,
			chain_cc = true,
			single_stone_eco = false,
			roll_cast_guard = true,
			roll_late_stone = true,
			cross_silence = true,
			mag_mode = 0,
			mag_skip_bkb = true,
			mag_spread_group = true,
			insec_vector = 0,
			insec_use_aghs = true,
			insec_use_blink = true,
			insec_silence_after = true,
			insec_protect_ranged = true,
			save_auto = false,
			save_allow_q = true,
			save_allow_aghs = true,
			escape_kick_blocker = true,
		},
		[2] = {
			combo_mode = 1,
			stone_reserve = 2,
			stone_burst_f = false,
			chain_cc = true,
			single_stone_eco = true,
			roll_cast_guard = true,
			roll_late_stone = true,
			cross_silence = true,
			mag_mode = 1,
			mag_skip_bkb = true,
			mag_spread_group = true,
			insec_vector = 0,
			insec_use_aghs = true,
			insec_use_blink = true,
			insec_silence_after = true,
			insec_protect_ranged = true,
			save_auto = true,
			save_allow_q = true,
			save_allow_aghs = true,
			escape_kick_blocker = true,
		},
	},
	SNAPSHOT_SWITCHES = {
		"items_enable", "linken_enable", "reflect_safe", "neutrals_enable", "stone_chain",
		"shared_silence", "auto_interrupt", "combat_interrupt", "orbwalk", "mag_early_spread",
		"timed_stasis", "trade_return", "smart_landing",
	},
	SNAPSHOT_ITEMS = {
		"item_spirit_vessel", "item_urn_of_shadows", "item_shivas_guard", "item_black_king_bar",
		"item_blink", "item_blood_grenade", "item_veil_of_discord", "item_orchid", "item_bloodthorn",
		"item_sheepstick", "item_rod_of_atos", "item_gungir", "item_nullifier", "item_ethereal_blade",
		"item_dagon", "item_blade_mail", "item_bloodstone", "item_essence_distiller", "item_heavens_halberd",
		"item_skypiercer",
	},
	HUD_INV_ITEMS = {},
}

do
	local ci = K.MS_DEFAULTS.combo_items
	local cat_keys = { "items_important", "items_semi", "items_other", "items_extra" }
	for c = 1, #cat_keys do
		local list = K.MS_DEFAULTS[cat_keys[c]]
		for i = 1, #list do
			ci[#ci + 1] = list[i]
		end
	end
	local inv_map = K.HUD_INV_ITEMS
	for i = 1, #ci do
		local id = ci[i][1]
		inv_map[id] = { w = "combo_items", item = id }
	end
	inv_map.item_dagon_2 = { w = "combo_items", item = "item_dagon" }
	inv_map.item_dagon_3 = { w = "combo_items", item = "item_dagon" }
	inv_map.item_dagon_4 = { w = "combo_items", item = "item_dagon" }
	inv_map.item_dagon_5 = { w = "combo_items", item = "item_dagon" }
	inv_map.item_overwhelming_blink = { w = "combo_items", item = "item_blink" }
	inv_map.item_swift_blink = { w = "combo_items", item = "item_blink" }
	inv_map.item_arcane_blink = { w = "combo_items", item = "item_blink" }
	for _, row in ipairs(K.MS_DEFAULTS.linken_items) do
		local id = row[1]
		local map = inv_map[id]
		if not map then
			map = { w = "linken_items", item = id }
			inv_map[id] = map
		end
		map.linken = true
	end
	if inv_map.item_dagon and inv_map.item_dagon.linken then
		inv_map.item_dagon_2.linken = true
		inv_map.item_dagon_3.linken = true
		inv_map.item_dagon_4.linken = true
		inv_map.item_dagon_5.linken = true
	end
	for _, row in ipairs(K.MS_DEFAULTS.escape_items) do
		local id = row[1]
		inv_map[id] = inv_map[id] or { w = "escape_items", item = id }
		inv_map[id].escape = true
	end
	local ni = K.MS_DEFAULTS.neutral_items
	for i = 1, #ni do
		local id = ni[i][1]
		inv_map[id] = { w = "neutral_items", item = id, neutral = true }
	end
end

local H = {}

function H.upd_escape_pat(s)
	return (tostring(s or ""):gsub("([%(%)%.%%%+%-%*%?%[%]%^%$])", "%%%1"))
end

function H.upd_parse_ver(s)
	local t = tostring(s or ""):gsub("^%s+", ""):gsub("%s+$", "")
	local a, b, c = t:match("^v?(%d+)%.(%d+)%.(%d+)$")
	if not a then
		return nil
	end
	return { tonumber(a), tonumber(b), tonumber(c) }
end

function H.upd_extract_ver(body, kind)
	if type(body) ~= "string" or #body == 0 then
		return nil
	end
	if body:sub(1, 3) == "\239\187\191" then
		body = body:sub(4)
	end
	if body:find("^%s*<") then
		return nil
	end
	if kind == "jsdelivr" then
		local v = body:match('"version"%s*:%s*"([^"]+)"')
		return v and H.upd_parse_ver(v) or nil
	elseif kind == "gh_release" then
		local assets_pos = body:find('"assets"%s*:')
		local head = assets_pos and body:sub(1, assets_pos - 1) or body
		if head:find('"draft"%s*:%s*true') or head:find('"prerelease"%s*:%s*true') then
			return nil
		end
		local v = head:match('"tag_name"%s*:%s*"([^"]+)"')
		return v and H.upd_parse_ver(v) or nil
	end
	if body:find("<", 1, true) then
		return nil
	end
	return H.upd_parse_ver(body)
end

function H.upd_ver_cmp(va, vb)
	if not va or not vb then return nil end
	for i = 1, 3 do
		if va[i] < vb[i] then return -1 end
		if va[i] > vb[i] then return 1 end
	end
	return 0
end

function H.upd_path_safe(path)
	if type(path) ~= "string" or path == "" then
		return false
	end
	if path:find("..", 1, true) then
		return false
	end
	if path:sub(1, 2) == "//" or path:sub(1, 2) == "\\\\" then
		return false
	end
	if path:find('[%*%?"<>|]') then
		return false
	end
	if path:match("^[A-Za-z]:[^/\\]") then
		return false
	end
	for i = 1, #path do
		local b = path:byte(i)
		if b < 32 or b > 126 then
			return false
		end
	end
	return true
end

function H.upd_read_file(path)
	if not H.upd_path_safe(path) or not io or type(io.open) ~= "function" then
		return nil
	end
	local f = io.open(path, "rb")
	if not f then
		return nil
	end
	local data = f:read("*a")
	f:close()
	return data
end

function H.upd_is_own_script(data)
	if type(data) ~= "string" or #data < K.UPD_MIN_BYTES then return false end
	local head = data:sub(1, math.min(#data, 393216))
	local tail = data:sub(-128)
	if not head:find(K.FINGERPRINT_KEY, 1, true) then return false end
	if not head:find('HERO_NAME%s*=%s*"' .. H.upd_escape_pat(K.HERO_NAME) .. '"') then return false end
	if not head:find('DB_KEY%s*=%s*"' .. H.upd_escape_pat(K.DB_KEY) .. '"') then return false end
	if not tail:find("return%s+script%s*$") then return false end
	return true
end

function H.upd_stage(path, bytes, replace_own)
	if not H.upd_path_safe(path) then return false end
	if H.upd_can_open(path) then
		if not replace_own or not H.upd_is_own_script(H.upd_read_file(path)) then
			return false
		end
	end
	local f = io.open(path, "wb")
	if not f then return false end
	local ok = f:write(bytes)
	local flushed = f:flush()
	local closed = f:close()
	return ok and flushed and closed and H.upd_read_file(path) == bytes or false
end

function H.upd_swap_rename(src, dst, old_path, expected_old)
	if os.rename(src, dst) then
		return true, false
	end
	if not H.upd_path_safe(old_path) then
		return false, false
	end
	if H.upd_can_open(old_path) then
		local cur_old = H.upd_read_file(old_path)
		if (expected_old == nil or cur_old ~= expected_old) and not H.upd_is_own_script(cur_old) then
			return false, false
		end
		if type(os.remove) ~= "function" or not os.remove(old_path) or H.upd_can_open(old_path) then
			return false, false
		end
	end
	if not os.rename(dst, old_path) then
		return false, false
	end
	if os.rename(src, dst) then
		return true, true
	end
	if os.rename(old_path, dst) then
		return false, false
	end
	return false, true
end

function H.upd_write_file(path, content)
	if not H.upd_path_safe(path) or type(content) ~= "string" or #content == 0 then return false end
	if not io or type(io.open) ~= "function" or not os or type(os.rename) ~= "function" then return false end
	local orig = H.upd_read_file(path)
	if not orig or #orig == 0 then return false end
	if orig == content then return true end
	local bak, tmp, old = path .. ".backup", path .. ".tmp", path .. ".old"
	if H.upd_read_file(bak) ~= orig and not H.upd_stage(bak, orig, true) then return false end
	if H.upd_read_file(tmp) ~= content and not H.upd_stage(tmp, content, true) then return false end
	if H.upd_read_file(path) ~= orig or H.upd_read_file(bak) ~= orig then return false end
	local replaced, used_old = H.upd_swap_rename(tmp, path, old, orig)
	if not replaced then
		if type(os.remove) == "function" and H.upd_read_file(tmp) == content then os.remove(tmp) end
		if H.upd_read_file(path) ~= orig and H.upd_read_file(bak) == orig then
			if used_old and H.upd_read_file(old) == orig then
				os.rename(old, path)
			end
			if H.upd_read_file(path) ~= orig and H.upd_stage(tmp, orig, true) then
				H.upd_swap_rename(tmp, path, path .. ".bad", nil)
			end
			if H.upd_read_file(path) ~= orig then
				local fr = io.open(path, "wb")
				if fr then
					fr:write(orig)
					fr:flush()
					fr:close()
				end
			end
			if Log and type(Log.Write) == "function" then Log.Write("[" .. K.SCRIPT_TITLE .. "] Recovery copy retained: " .. bak) end
		end
		return false
	end
	if H.upd_read_file(path) ~= content then
		if H.upd_read_file(bak) == orig and H.upd_stage(tmp, orig, true) then
			local bad = path .. ".bad"
			local restored, used_bad = H.upd_swap_rename(tmp, path, bad, nil)
			if restored and H.upd_read_file(path) == orig then
				if used_bad and type(os.remove) == "function" then os.remove(bad) end
				if used_old and type(os.remove) == "function" and H.upd_read_file(old) == orig then os.remove(old) end
				return false
			end
		end
		if Log and type(Log.Write) == "function" then Log.Write("[" .. K.SCRIPT_TITLE .. "] Recovery copy retained: " .. bak) end
		return false
	end
	if used_old and type(os.remove) == "function" and H.upd_read_file(old) == orig then os.remove(old) end
	if type(os.remove) == "function" and H.upd_read_file(bak) == orig then os.remove(bak) end
	return true
end

function H.upd_validate_script(body, target_ver)
	if type(body) ~= "string" or #body < K.UPD_MIN_BYTES then
		return false
	end
	if body:sub(1, 3) == "\239\187\191" then
		body = body:sub(4)
	end
	if body:find("^%s*<") then
		return false
	end
	local rv = body:match('^%s*VERSION%s*=%s*"([^"]+)"') or body:match('\r?\n%s*VERSION%s*=%s*"([^"]+)"')
	local rv_t = H.upd_parse_ver(rv)
	local tv_t = H.upd_parse_ver(target_ver)
	if not rv_t or not tv_t or H.upd_ver_cmp(rv_t, tv_t) ~= 0 then
		return false
	end
	if not body:find("return%s+script%s*$") then
		return false
	end
	if type(load) == "function" then
		local chunk = load(body, K.DB_KEY .. "_upd", "t")
		if not chunk then
			return false
		end
	end
	return true
end

function H.open_db_branch(parent, key, create)
	if type(parent) ~= "userdata" and type(parent) ~= "table" then
		return nil
	end
	if parent[key] == nil then
		if not create then
			return nil
		end
		parent[key] = {}
	end
	local branch = parent[key]
	if type(branch) == "userdata" or type(branch) == "table" then
		return branch
	end
	return nil
end

function H.upd_kv_get(key, def)
	local branch = H.open_db_branch(db, K.DB_KEY, false)
	if branch then
		local v = branch[key]
		if v ~= nil and v ~= "" then
			return v
		end
	end
	return def
end

function H.upd_kv_set(key, val)
	local should_create = (val ~= nil and val ~= "")
	local branch = H.open_db_branch(db, K.DB_KEY, should_create)
	if branch then
		if not should_create then
			branch[key] = nil
		else
			branch[key] = val
		end
	end
end

function H.upd_can_open(path)
	if not H.upd_path_safe(path) or not io or type(io.open) ~= "function" then
		return false
	end
	local f = io.open(path, "rb")
	if not f then
		return false
	end
	f:close()
	return true
end

function H.upd_scripts_dir()
	if H.upd_can_open("scripts/" .. K.UPD_FILE) or H.upd_can_open("debug.log") or H.upd_can_open("gui.json") then
		return "scripts", "."
	end
	local dir = ""
	if Engine and type(Engine.GetCheatDirectory) == "function" then
		dir = tostring(Engine.GetCheatDirectory() or ""):gsub("\\", "/"):gsub("/+$", "")
	end
	if H.upd_path_safe(dir) then
		return dir .. "/scripts", dir
	end
	return nil, nil
end

function H.upd_is_browser_dup_name(fname)
	local name = tostring(fname or ""):lower()
	local stem = H.upd_escape_pat(K.UPD_FILE:lower():gsub("%.lua$", ""))
	return name:match("^" .. stem .. "%s*%(%d+%)%.lua$") ~= nil
		or name:match("^" .. stem .. " %(%d+%) %(%d+%)%.lua$") ~= nil
		or name:match("^" .. stem .. "[_%-]%d+%.lua$") ~= nil
		or name:match("^" .. stem .. " %- copy%.lua$") ~= nil
end

function H.upd_read_log_scripts(cheat_dir)
	local out = {}
	if not cheat_dir or not io or type(io.open) ~= "function" then
		return out
	end
	local log_path = (cheat_dir == "." or cheat_dir == "") and "debug.log" or (cheat_dir .. "/debug.log")
	if not H.upd_path_safe(log_path) then
		return out
	end
	local f = io.open(log_path, "rb")
	if not f then
		return out
	end
	local txt = nil
	if type(f.seek) == "function" then
		local sz = f:seek("end")
		if type(sz) == "number" then
			f:seek("set", math.max(0, sz - 65536))
			txt = f:read(65536)
		end
	end
	if not txt then
		txt = f:read("*a")
	end
	f:close()
	if type(txt) ~= "string" or #txt == 0 then
		return out
	end
	local last_pos = nil
	local from = 1
	while true do
		local p = txt:find("loaded userscripts:", from, true)
		if not p then
			break
		end
		last_pos = p + 19
		from = last_pos
	end
	if not last_pos then
		return out
	end
	local chunk = txt:sub(last_pos)
	local started = false
	for raw in chunk:gmatch("([^\r\n]*)[\r\n]?") do
		local line = raw:gsub("^%s+", ""):gsub("%s+$", "")
		if line == "" then
			if started then
				break
			end
		else
			local valid = line:find("%.lua$") and (not line:find('[/\\:%*%?"<>|]')) and (not line:find("..", 1, true)) and H.upd_path_safe(line)
			if not valid then
				if started then
					break
				end
			else
				started = true
				out[#out + 1] = line
			end
		end
	end
	return out
end

function H.upd_inspect_file(path, fname)
	if not H.upd_path_safe(path) or not io or type(io.open) ~= "function" then
		return nil
	end
	local f = io.open(path, "rb")
	if not f then
		return nil
	end
	local sz = nil
	local head_txt, tail_txt = nil, nil
	if type(f.seek) == "function" then
		sz = f:seek("end")
		if type(sz) == "number" then
			if sz < K.UPD_MIN_BYTES then
				f:close()
				return nil
			end
			f:seek("set", 0)
			head_txt = f:read(math.min(sz, 393216))
			f:seek("set", math.max(0, sz - 128))
			tail_txt = f:read(128)
		end
	end
	if not head_txt then
		head_txt = f:read("*a")
		tail_txt = head_txt and head_txt:sub(-128) or ""
		sz = head_txt and #head_txt or 0
	end
	f:close()
	if type(head_txt) ~= "string" or #head_txt < K.UPD_MIN_BYTES or type(tail_txt) ~= "string" then
		return nil
	end
	if not head_txt:find(K.FINGERPRINT_KEY, 1, true) then
		return nil
	end
	if not head_txt:find('HERO_NAME%s*=%s*"' .. H.upd_escape_pat(K.HERO_NAME) .. '"') then
		return nil
	end
	if not head_txt:find('DB_KEY%s*=%s*"' .. H.upd_escape_pat(K.DB_KEY) .. '"') then
		return nil
	end
	if not tail_txt:find("return%s+script%s*$") then
		return nil
	end
	local ver = head_txt:match('\r?\n%s*VERSION%s*=%s*"(v?%d+%.%d+%.%d+)"') or head_txt:match('^%s*VERSION%s*=%s*"(v?%d+%.%d+%.%d+)"')
	local ver_t = H.upd_parse_ver(ver) or { 0, 0, 0 }
	return {
		name = fname,
		path = path,
		size = sz,
		known_ver = ver ~= nil,
		ver = ver or "v0.0.0",
		ver_t = ver_t,
		is_canon = (fname:lower() == K.UPD_FILE:lower()),
	}
end

function H.upd_scan_files(include_log)
	local sdir, cdir = H.upd_scripts_dir()
	if not sdir then
		return {}
	end
	local cands = {}
	local seen = {}
	local function add_cand(nm)
		if type(nm) ~= "string" or nm == "" then
			return
		end
		local low = nm:lower()
		if not seen[low] then
			seen[low] = true
			cands[#cands + 1] = nm
		end
	end
	if include_log and cdir then
		local logged = H.upd_read_log_scripts(cdir)
		for i = 1, #logged do
			add_cand(logged[i])
		end
	end
	local stem = K.UPD_FILE:gsub("%.lua$", "")
	add_cand(K.UPD_FILE)
	for i = 1, 25 do
		add_cand(stem .. " (" .. tostring(i) .. ").lua")
	end
	for i = 1, 15 do
		add_cand(stem .. "(" .. tostring(i) .. ").lua")
		add_cand(stem .. "_" .. tostring(i) .. ".lua")
		add_cand(stem .. "-" .. tostring(i) .. ".lua")
	end
	add_cand(stem .. " (1) (1).lua")
	add_cand(stem .. " (2) (1).lua")
	add_cand(stem .. " - Copy.lua")
	local found = {}
	for i = 1, #cands do
		local nm = cands[i]
		local rec = H.upd_inspect_file(sdir .. "/" .. nm, nm)
		if rec then
			found[#found + 1] = rec
		end
	end
	return found
end

function H.upd_clean_copies(canon_path, bytes, files)
	local removed, locked = 0, 0
	if not canon_path or not bytes or not H.upd_path_safe(canon_path) then return 0, #files, false end
	local prefix = canon_path:match("^(.*[/])")
	if not prefix or canon_path:lower() ~= (prefix .. K.UPD_FILE):lower() then return 0, #files, false end
	for i = 1, #files do
		local f = files[i]
		if not f.is_canon and f.path:lower() ~= canon_path:lower() then
			local allowed = f.path == prefix .. f.name and H.upd_is_browser_dup_name(f.name)
				and H.upd_path_safe(f.path) and f.known_ver and f.size == #bytes
			if allowed and os and type(os.remove) == "function"
				and H.upd_read_file(canon_path) == bytes and H.upd_read_file(f.path) == bytes
				and os.remove(f.path) and not H.upd_can_open(f.path) then
				removed = removed + 1
			else
				locked = locked + 1
				if Log and type(Log.Write) == "function" then
					Log.Write("[" .. K.SCRIPT_TITLE .. "] Kept unverified, differing or locked copy: " .. f.name)
				end
			end
		end
	end
	return removed, locked, false
end

function H.upd_consolidate_files()
	local files = H.upd_scan_files(true)
	if #files <= 1 then return 0, 0, false end
	for i = 1, #files do
		local f = files[i]
		if f.is_canon and f.known_ver then
			local bytes = H.upd_read_file(f.path)
			if bytes and H.upd_validate_script(bytes, f.ver) then
				return H.upd_clean_copies(f.path, bytes, files)
			end
		end
	end
	return 0, #files, false
end

do
	local gtab = (type(_G) == "table") and _G or nil
	local inst_key = "__" .. K.DB_KEY .. "_inst"
	local scan_key = "__" .. K.DB_KEY .. "_scan"
	local cb_mgr = gtab and gtab["CallbacksManager"] or nil
	local load_gen = (type(cb_mgr) == "table" and tonumber(cb_mgr.load_count)) or 0
	local now_clk = (os and type(os.clock) == "function") and os.clock() or 0
	local prev = gtab and gtab[inst_key] or nil
	local same_pass = type(prev) == "table" and prev.loaded == false and prev.gen == load_gen and math.abs(now_clk - (prev.at or 0)) < 15.0
	if same_pass then
		prev.blocked = (prev.blocked or 0) + 1
		if Log and type(Log.Write) == "function" then
			Log.Write("[" .. K.SCRIPT_TITLE .. "] Skipped duplicate instance (" .. K.VERSION .. "), primary " .. tostring(prev.ver or "") .. " is already active")
		end
		return {}
	end
	local scan = gtab and gtab[scan_key] or nil
	local disk_files = nil
	if type(scan) == "table" and scan.gen == load_gen and math.abs(now_clk - (scan.at or 0)) < 15.0 and type(scan.files) == "table" then
		disk_files = scan.files
	else
		disk_files = H.upd_scan_files(true)
		if gtab then
			gtab[scan_key] = { gen = load_gen, at = now_clk, files = disk_files }
		end
	end
	local my_ver_t = H.upd_parse_ver(K.VERSION)
	if my_ver_t and #disk_files >= 2 then
		for i = 1, #disk_files do
			local f = disk_files[i]
			if H.upd_ver_cmp(f.ver_t, my_ver_t) > 0 then
				if Log and type(Log.Write) == "function" then
					Log.Write("[" .. K.SCRIPT_TITLE .. "] Yielding " .. K.VERSION .. " to newer file " .. f.name .. " (" .. f.ver .. ")")
				end
				return {}
			end
		end
	end
	local prev_menu = Menu and type(Menu.Find) == "function" and (
		Menu.Find("Heroes", "Hero List", K.TAB_NAME, "Основные настройки", K.FINGERPRINT_KEY, "esp_enable") ~= nil
		or Menu.Find("Heroes", "Hero List", K.TAB_NAME, "Main Settings", "esp_group_main", "esp_enable") ~= nil
	)
	if prev_menu and #disk_files >= 2 then
		local shim_inst = { gen = load_gen, loaded = false, ver = K.VERSION, at = now_clk, cleanup_only = true }
		if gtab then
			gtab[inst_key] = shim_inst
		end
		local shim_done = false
		local shim_reload_at = nil
		return {
			OnScriptsLoaded = function()
				shim_inst.loaded = true
				if shim_done then
					return
				end
				shim_done = true
				if gtab then
					gtab[scan_key] = nil
				end
				local removed, locked = H.upd_consolidate_files()
				if removed > 0 then
					H.upd_kv_set("dup_cleaned", tostring(removed))
					local now_ts = (os and type(os.time) == "function") and os.time() or 0
					local last_ts = tonumber(H.upd_kv_get("dup_reload_at", 0)) or 0
					if now_ts == 0 or (now_ts - last_ts) >= 60 then
						shim_reload_at = ((os and type(os.clock) == "function") and os.clock() or 0) + 1.0
					elseif Render and type(Render.CenteredNotification) == "function" then
						Render.CenteredNotification(string.format(L("esp_upd_toast_dedup"), removed, K.UPD_FILE), 7.0)
					end
				elseif locked > 0 and Render and type(Render.CenteredNotification) == "function" then
					Render.CenteredNotification(string.format(L("esp_upd_toast_dedup_lock"), locked), 9.0)
				end
			end,
			OnUpdateEx = function()
				if not shim_reload_at then
					return
				end
				local in_game = Engine and type(Engine.IsInGame) == "function" and Engine.IsInGame()
				if in_game then
					return
				end
				local clk = (os and type(os.clock) == "function") and os.clock() or 0
				if clk >= shim_reload_at then
					if H.upd_any_other_downloading and H.upd_any_other_downloading() then
						shim_reload_at = clk + 1.0
						return
					end
					shim_reload_at = nil
					local now_ts = (os and type(os.time) == "function") and os.time() or 0
					if now_ts > 0 then
						H.upd_kv_set("dup_reload_at", now_ts)
					end
					if Engine and type(Engine.ReloadScriptSystem) == "function" then
						Engine.ReloadScriptSystem()
					end
				end
			end,
		}
	end
	if gtab then
		gtab[inst_key] = { gen = load_gen, loaded = false, ver = K.VERSION, at = now_clk, cleanup_only = false }
	end
end

local ui = {}

do
	local hero_tab = UI.Find("Heroes", "Hero List", K.TAB_NAME)
	if not hero_tab then
		hero_tab = UI.Create("Heroes", "Hero List", K.TAB_NAME)
	end
	hero_tab:Image(K.HERO_ICON)
	hero_tab:LinkHero(Engine.GetHeroIDByName(K.HERO_NAME) or K.HERO_ID, Enum.Attributes.DOTA_ATTRIBUTE_STRENGTH)

	local main_tab = hero_tab:Create("Основные настройки")
	local left = main_tab:Create("esp_grp_hero", Enum.GroupSide.Left)
	local right = main_tab:Create("esp_group_items", Enum.GroupSide.Right)

	local extra_tab = hero_tab:Create("Индивидуальная настройка")
	local g_target = extra_tab:Create("esp_grp_target", Enum.GroupSide.Left)
	local g_save = extra_tab:Create("esp_group_save", Enum.GroupSide.Left)
	local g_hnr = extra_tab:Create("esp_grp_hnr", Enum.GroupSide.Right)
	local g_ind = extra_tab:Create("esp_grp_ind", Enum.GroupSide.Right)

	local update_tab = hero_tab:Create("Обновление")
	local g_upd = update_tab:Create("esp_group_update", Enum.GroupSide.Left)

	ui.enable = left:Switch("esp_enable", true, "\u{f00c}")
	ui.enable:ToolTip("esp_enable_tip")
	local g_extra = ui.enable:Gear("esp_gear_extra")
	ui.role_preset = g_extra:Combo("esp_role_preset", { "esp_preset_mid", "esp_preset_offlane", "esp_preset_support" }, 0)
	ui.role_preset:Icon("\u{f0c0}")
	ui.role_preset:ToolTip("esp_role_preset_tip")
	ui.apply_preset = g_extra:Button("esp_apply_preset", function() end)
	ui.apply_preset:Icon("\u{f00c}")
	ui.apply_preset:ToolTip("esp_apply_preset_tip")
	ui.restore_preset = g_extra:Button("esp_restore_preset", function() end)
	ui.restore_preset:Icon("\u{f0e2}")
	ui.restore_preset:ToolTip("esp_restore_preset_tip")
	ui.restore_preset:Visible(false)
	ui.repair_preset = g_extra:Button("esp_repair_preset", function() end)
	ui.repair_preset:Icon("\u{f187}")
	ui.repair_preset:ToolTip("esp_repair_preset_tip")
	ui.repair_preset:Visible(false)
	ui.preset_error = g_extra:Label("esp_preset_error", "\u{f071}")
	ui.preset_error:Visible(false)
	ui.debug_trace = g_extra:Switch("esp_debug_trace", false, "\u{f188}")
	ui.debug_trace:ToolTip("esp_debug_trace_tip")

	ui.combo_key = left:Bind("esp_combo_key", Enum.ButtonCode.KEY_NONE, "\u{e1c1}")
	ui.combo_key:ToolTip("esp_combo_key_tip")

	ui.lbl_binds = left:Label("esp_lbl_binds", "\u{f11c}")
	local g_binds = ui.lbl_binds:Gear("esp_gear_binds")
	ui.two_keys = g_binds:Switch("esp_two_keys", true, "\u{f074}")
	ui.two_keys:ToolTip("esp_two_keys_tip")
	ui.escape_key = g_binds:Bind("esp_escape_key", Enum.ButtonCode.KEY_NONE, K.ICON_W)
	ui.escape_key:ToolTip("esp_escape_key_tip")
	ui.insec_key = g_binds:Bind("esp_insec_key", Enum.ButtonCode.KEY_NONE, K.ICON_Q)
	ui.insec_key:ToolTip("esp_insec_key_tip")
	ui.save_key = g_binds:Bind("esp_save_key", Enum.ButtonCode.KEY_NONE, K.ICON_E)
	ui.save_key:ToolTip("esp_save_key_tip")
	ui.trade_key = g_binds:Bind("esp_trade_key", Enum.ButtonCode.KEY_NONE, K.ICON_Q)
	ui.trade_key:ToolTip("esp_trade_key_tip")

	ui.combo_abilities = left:MultiSelect("esp_combo_abilities", K.MS_DEFAULTS.abilities, true)
	ui.combo_abilities:Icon("\u{f890}")
	ui.combo_abilities:ToolTip("esp_combo_abilities_tip")

	ui.lbl_spells = left:Label("esp_lbl_spells", "\u{f890}")
	local g_spells = ui.lbl_spells:Gear("esp_gear_spells")

	ui.lbl_combo = g_spells:Label("esp_lbl_combo", "\u{f0e7}")
	local g_combo = ui.lbl_combo:Gear("esp_gear_combo")
	ui.play_style = g_combo:Combo("esp_play_style", { "esp_style_fast", "esp_style_auto", "esp_style_safe" }, 0)
	ui.play_style:Icon("\u{f140}")
	ui.play_style:ToolTip("esp_play_style_tip")
	do
		local prior = g_combo:Combo("esp_combo_mode", { "esp_cm_adaptive", "esp_cm_silence", "esp_cm_roll", "esp_iv_auto" }, 0)
		prior:Visible(false)
		local selected = prior:Get()
		local initial = (selected == 1 or selected == 2) and selected or 0
		ui.combo_mode = g_combo:Combo("esp_combo_opener", { "esp_cm_adaptive", "esp_cm_silence", "esp_cm_roll" }, initial)
	end
	ui.combo_mode:Icon("\u{f0e7}")
	ui.combo_mode:ToolTip("esp_combo_mode_tip")
	ui.smart_entry = g_combo:Switch("esp_smart_entry", true, K.ICON_W)
	ui.smart_entry:ToolTip("esp_smart_entry_tip")
	ui.entry_margin = g_combo:Slider("esp_entry_margin", 0, 100, 0, "%d")
	ui.entry_margin:Icon("\u{f132}")
	ui.entry_margin:ToolTip("esp_entry_margin_tip")
	ui.chain_cc = g_combo:Switch("esp_chain_cc", true, K.ICON_E)
	ui.chain_cc:ToolTip("esp_chain_cc_tip")
	ui.single_stone_eco = g_combo:Switch("esp_single_stone_eco", true, K.ICON_D)
	ui.single_stone_eco:ToolTip("esp_single_stone_eco_tip")
	ui.stone_chain = g_combo:Switch("esp_stone_chain", true, "\u{f0c1}")
	ui.stone_chain:ToolTip("esp_stone_chain_tip")
	ui.roll_cast_guard = g_combo:Switch("esp_roll_cast_guard", true, K.ICON_W)
	ui.roll_cast_guard:ToolTip("esp_roll_cast_guard_tip")
	ui.roll_late_stone = g_combo:Switch("esp_roll_late_stone", true, K.ICON_W)
	ui.roll_late_stone:ToolTip("esp_roll_late_stone_tip")
	ui.cross_silence = g_combo:Switch("esp_cross_silence", true, K.ICON_E)
	ui.cross_silence:ToolTip("esp_cross_silence_tip")
	ui.shared_silence = g_combo:Switch("esp_shared_silence", true, K.ICON_R)
	ui.shared_silence:ToolTip("esp_shared_silence_tip")

	ui.lbl_mag = g_spells:Label("esp_lbl_mag", "\u{f1e0}")
	ui.lbl_mag:Image(K.ICON_R)
	local g_mag = ui.lbl_mag:Gear("esp_gear_mag")
	ui.mag_mode = g_mag:Combo("esp_mag_mode", { "esp_mm_smart", "esp_mm_combo", "esp_mm_always", "esp_mm_off" }, 0)
	ui.mag_mode:Image(K.ICON_R)
	ui.mag_mode:ToolTip("esp_mag_mode_tip")
	ui.mag_skip_bkb = g_mag:Switch("esp_mag_skip_bkb", true, "panorama/images/items/black_king_bar_png.vtex_c")
	ui.mag_skip_bkb:ToolTip("esp_mag_skip_bkb_tip")
	ui.mag_spread_group = g_mag:Switch("esp_mag_spread_group", true, K.ICON_R)
	ui.mag_spread_group:ToolTip("esp_mag_spread_group_tip")
	ui.mag_early_spread = g_mag:Switch("esp_mag_early_spread", true, "\u{f1e0}")
	ui.mag_early_spread:ToolTip("esp_mag_early_spread_tip")
	ui.mag_early_min = g_mag:Slider("esp_mag_early_min", 1, 4, 1, "%d")
	ui.mag_early_min:Icon("\u{f0c0}")
	ui.mag_early_min:ToolTip("esp_mag_early_min_tip")

	ui.lbl_insec = g_spells:Label("esp_lbl_insec", "\u{f05b}")
	ui.lbl_insec:Image(K.ICON_Q)
	local g_insec = ui.lbl_insec:Gear("esp_gear_insec")
	ui.insec_vector = g_insec:Combo("esp_insec_vector", { "esp_iv_auto", "esp_iv_ally", "esp_iv_tower", "esp_iv_cursor" }, 0)
	ui.insec_vector:Image(K.ICON_Q)
	ui.insec_vector:ToolTip("esp_insec_vector_tip")
	ui.insec_use_aghs = g_insec:Switch("esp_insec_use_aghs", true, K.ICON_F)
	ui.insec_use_aghs:ToolTip("esp_insec_use_aghs_tip")
	ui.insec_use_blink = g_insec:Switch("esp_insec_use_blink", true, "panorama/images/items/blink_png.vtex_c")
	ui.insec_use_blink:ToolTip("esp_insec_use_blink_tip")
	ui.insec_silence_after = g_insec:Switch("esp_insec_silence_after", true, K.ICON_E)
	ui.insec_silence_after:ToolTip("esp_insec_silence_after_tip")
	ui.insec_protect_ranged = g_insec:Switch("esp_insec_protect_ranged", true, "\u{f132}")
	ui.insec_protect_ranged:ToolTip("esp_insec_protect_ranged_tip")
	ui.insec_ally_prio = g_insec:Combo("esp_insec_ally_prio", { "esp_ia_auto", "esp_ia_core", "esp_ia_closest", "esp_ia_selected" }, 0)
	ui.insec_ally_prio:Icon("\u{f0c0}")
	ui.insec_ally_prio:ToolTip("esp_insec_ally_prio_tip")
	ui.smart_landing = g_insec:Switch("esp_smart_landing", true, "\u{f05b}")
	ui.smart_landing:ToolTip("esp_smart_landing_tip")

	ui.stone_reserve = g_spells:Slider("esp_stone_reserve", 0, 6, 0, "%d")
	ui.stone_reserve:Image(K.ICON_D)
	ui.stone_reserve:ToolTip("esp_stone_reserve_tip")
	ui.stone_burst_f = g_spells:Switch("esp_stone_burst_f", true, K.ICON_F)
	ui.stone_burst_f:ToolTip("esp_stone_burst_f_tip")
	ui.manual_assist = g_spells:Switch("esp_manual_assist", true, K.ICON_D)
	ui.manual_assist:ToolTip("esp_manual_assist_tip")
	ui.manual_w = g_spells:Combo("esp_manual_w", { "esp_manual_w_click", "esp_manual_w_long", "esp_mm_off" }, 2)
	ui.manual_w:Image(K.ICON_W)
	ui.manual_w:ToolTip("esp_manual_w_tip")
	ui.trade_return = g_spells:Switch("esp_trade_return", true, K.ICON_E)
	ui.trade_return:ToolTip("esp_trade_return_tip")
	ui.creep_hint = g_spells:Switch("esp_creep_hint", false, "\u{f0eb}")
	ui.creep_hint:ToolTip("esp_creep_hint_tip")

	ui.lbl_items_usage = right:Label("esp_lbl_items_usage", "\u{e196}")
	ui.lbl_items_usage:ToolTip("esp_lbl_items_usage_tip")
	local g_usage = ui.lbl_items_usage:Gear("esp_gear_items_usage")
	ui.items_important = g_usage:MultiSelect("esp_items_important", K.MS_DEFAULTS.items_important, true)
	ui.items_important:ToolTip("esp_items_important_tip")
	ui.items_semi = g_usage:MultiSelect("esp_items_semi", K.MS_DEFAULTS.items_semi, true)
	ui.items_semi:ToolTip("esp_items_semi_tip")
	ui.items_other = g_usage:MultiSelect("esp_items_other", K.MS_DEFAULTS.items_other, true)
	ui.items_other:ToolTip("esp_items_other_tip")
	ui.items_extra = g_usage:MultiSelect("esp_items_extra", K.MS_DEFAULTS.items_extra, true)
	ui.items_extra:ToolTip("esp_items_extra_tip")
	ui.neutral_items = g_usage:MultiSelect("esp_neutral_items", K.MS_DEFAULTS.neutral_items, true)
	ui.neutral_items:ToolTip("esp_neutral_items_tip")

	do
		local cat_widgets = {
			{ ui.items_important, K.MS_DEFAULTS.items_important },
			{ ui.items_semi, K.MS_DEFAULTS.items_semi },
			{ ui.items_other, K.MS_DEFAULTS.items_other },
			{ ui.items_extra, K.MS_DEFAULTS.items_extra },
		}
		local owner_map = {}
		for c = 1, #cat_widgets do
			local w = cat_widgets[c][1]
			local rows = cat_widgets[c][2]
			for i = 1, #rows do
				owner_map[rows[i][1]] = w
			end
		end
		ui.combo_items = {
			disabled = false,
			Get = function(_, id)
				local w = id and owner_map[id] or nil
				if not w then
					return nil
				end
				return w:Get(id)
			end,
			Set = function(_, id, val)
				local w = id and owner_map[id] or nil
				if w then
					w:Set(id, val)
				end
			end,
			ListEnabled = function()
				local out = {}
				for c = 1, #cat_widgets do
					local w = cat_widgets[c][1]
					if w and type(w.ListEnabled) == "function" then
						local list = w:ListEnabled()
						if type(list) == "table" then
							for i = 1, #list do
								out[#out + 1] = list[i]
							end
						end
					end
				end
				return out
			end,
			Disabled = function(self, v)
				local flag = (v == true)
				self.disabled = flag
				for c = 1, #cat_widgets do
					cat_widgets[c][1]:Disabled(flag)
				end
			end,
			SetCallback = function(_, fn)
				for c = 1, #cat_widgets do
					local w = cat_widgets[c][1]
					if w and type(w.SetCallback) == "function" then
						w:SetCallback(fn)
					end
				end
			end,
		}
	end

	ui.lbl_team_items = right:Label("esp_lbl_team_items", "\u{e05c}")
	ui.lbl_team_items:ToolTip("esp_lbl_team_items_tip")
	local g_team = ui.lbl_team_items:Gear("esp_gear_team_items")
	ui.team_pipe = g_team:Slider("esp_team_pipe", 1, 5, 1, "%d")
	ui.team_pipe:Image("panorama/images/items/pipe_png.vtex_c")
	ui.team_pipe:ToolTip("esp_team_pipe_tip")
	ui.team_crimson = g_team:Slider("esp_team_crimson", 1, 5, 1, "%d")
	ui.team_crimson:Image("panorama/images/items/crimson_guard_png.vtex_c")
	ui.team_crimson:ToolTip("esp_team_crimson_tip")
	ui.team_greaves = g_team:Slider("esp_team_greaves", 1, 5, 2, "%d")
	ui.team_greaves:Image("panorama/images/items/guardian_greaves_png.vtex_c")
	ui.team_greaves:ToolTip("esp_team_greaves_tip")
	ui.team_bearing = g_team:Slider("esp_team_bearing", 1, 5, 2, "%d")
	ui.team_bearing:Image("panorama/images/items/boots_of_bearing_png.vtex_c")
	ui.team_bearing:ToolTip("esp_team_bearing_tip")
	ui.team_shivas = g_team:Slider("esp_team_shivas", 1, 5, 1, "%d")
	ui.team_shivas:Image("panorama/images/items/shivas_guard_png.vtex_c")
	ui.team_shivas:ToolTip("esp_team_shivas_tip")
	ui.distiller_ally = g_team:Switch("esp_distiller_ally", false, "panorama/images/items/essence_distiller_png.vtex_c")
	ui.distiller_ally:ToolTip("esp_distiller_ally_tip")
	ui.distiller_pct = g_team:Slider("esp_distiller_pct", 10, 90, 45, "%d%%")
	ui.distiller_pct:Icon("\u{f21e}")
	ui.distiller_pct:ToolTip("esp_distiller_pct_tip")

	ui.lbl_items_cond = right:Label("esp_lbl_items_cond", "\u{f1de}")
	ui.lbl_items_cond:ToolTip("esp_lbl_items_cond_tip")
	local g_cond = ui.lbl_items_cond:Gear("esp_gear_items_cond")
	ui.items_enable = g_cond:Switch("esp_items_enable", true, "\u{f290}")
	ui.items_enable:ToolTip("esp_items_enable_tip")
	ui.neutrals_enable = g_cond:Switch("esp_neutrals_enable", true, "panorama/images/items/minotaur_horn_png.vtex_c")
	ui.neutrals_enable:ToolTip("esp_neutrals_enable_tip")
	ui.bkb_distance = g_cond:Slider("esp_bkb_distance", 250, 850, 580, "%d")
	ui.bkb_distance:Image("panorama/images/items/black_king_bar_png.vtex_c")
	ui.bkb_distance:ToolTip("esp_bkb_distance_tip")
	ui.bloodstone_hp = g_cond:Slider("esp_bloodstone_hp", 10, 100, 90, "%d%%")
	ui.bloodstone_hp:Image("panorama/images/items/bloodstone_png.vtex_c")
	ui.bloodstone_hp:ToolTip("esp_bloodstone_hp_tip")
	ui.blade_mail_hp = g_cond:Slider("esp_blade_mail_hp", 20, 100, 100, "%d%%")
	ui.blade_mail_hp:Image("panorama/images/items/blade_mail_png.vtex_c")
	ui.blade_mail_hp:ToolTip("esp_blade_mail_hp_tip")
	ui.grenade_hp = g_cond:Slider("esp_grenade_hp", 100, 600, 250, "%d")
	ui.grenade_hp:Image("panorama/images/items/blood_grenade_png.vtex_c")
	ui.grenade_hp:ToolTip("esp_grenade_hp_tip")

	ui.lbl_linken = right:Label("esp_lbl_linken", "\u{f09c}")
	ui.lbl_linken:Image("panorama/images/items/sphere_png.vtex_c")
	ui.lbl_linken:ToolTip("esp_lbl_linken_tip")
	local g_lk = ui.lbl_linken:Gear("esp_gear_linken")
	ui.linken_enable = g_lk:Switch("esp_linken_enable", true, "panorama/images/items/sphere_png.vtex_c")
	ui.linken_enable:ToolTip("esp_linken_enable_tip")
	ui.reflect_safe = g_lk:Switch("esp_reflect_safe", true, "panorama/images/items/lotus_orb_png.vtex_c")
	ui.reflect_safe:ToolTip("esp_reflect_safe_tip")
	ui.linken_items = g_lk:MultiSelect("esp_linken_items", K.MS_DEFAULTS.linken_items, true)
	ui.linken_items:Image("panorama/images/items/sphere_png.vtex_c")
	ui.linken_items:DragAllowed(true)
	ui.linken_items:ToolTip("esp_linken_items_tip")

	ui.target_mode = g_target:Combo("esp_target_mode", { "esp_target_hold", "esp_target_follow" }, 0)
	ui.target_mode:Icon("\u{f05b}")
	ui.target_mode:ToolTip("esp_target_mode_tip")
	ui.cursor_radius = g_target:Slider("esp_cursor_radius", 250, 1200, 700, "%d")
	ui.cursor_radius:Icon("\u{e024}")
	ui.cursor_radius:ToolTip("esp_cursor_radius_tip")
	ui.target_marker = g_target:Switch("esp_target_marker", true, "\u{f649}")
	ui.target_marker:ToolTip("esp_target_marker_tip")

	ui.save_auto = g_save:Switch("esp_save_auto", false, "\u{f132}")
	ui.save_auto:ToolTip("esp_save_auto_tip")
	ui.save_mode = g_save:Combo("esp_save_mode", { "esp_iv_auto", "esp_save_first", "esp_save_only" }, 0)
	ui.save_mode:Icon("\u{f4c4}")
	ui.save_mode:ToolTip("esp_save_mode_tip")
	ui.save_blink = g_save:Switch("esp_save_blink", true, "panorama/images/items/blink_png.vtex_c")
	ui.save_blink:ToolTip("esp_save_blink_tip")
	ui.save_roll = g_save:Switch("esp_save_roll", true, K.ICON_W)
	ui.save_roll:ToolTip("esp_save_roll_tip")
	ui.save_allow_q = g_save:Switch("esp_save_allow_q", true, K.ICON_Q)
	ui.save_allow_q:ToolTip("esp_save_allow_q_tip")
	ui.save_allow_aghs = g_save:Switch("esp_save_allow_aghs", true, K.ICON_F)
	ui.save_allow_aghs:ToolTip("esp_save_allow_aghs_tip")
	ui.escape_kick_blocker = g_save:Switch("esp_escape_kick_blocker", true, K.ICON_Q)
	ui.escape_kick_blocker:ToolTip("esp_escape_kick_blocker_tip")
	ui.escape_dir = g_save:Combo("esp_escape_dir", { "esp_ed_cursor", "esp_ed_base" }, 0)
	ui.escape_dir:Image(K.ICON_W)
	ui.escape_dir:ToolTip("esp_escape_dir_tip")
	ui.escape_items = g_save:MultiSelect("esp_escape_items", K.MS_DEFAULTS.escape_items, false)
	ui.escape_items:Image("panorama/images/items/glimmer_cape_png.vtex_c")
	ui.escape_items:ToolTip("esp_escape_items_tip")
	ui.escape_eul_hp = g_save:Slider("esp_escape_eul_hp", 5, 35, 22, "%d%%")
	ui.escape_eul_hp:Image("panorama/images/items/cyclone_png.vtex_c")
	ui.escape_eul_hp:ToolTip("esp_escape_eul_hp_tip")
	ui.timed_stasis = g_save:Switch("esp_timed_stasis", true, "\u{f017}")
	ui.timed_stasis:ToolTip("esp_timed_stasis_tip")
	ui.auto_interrupt = g_save:Switch("esp_auto_interrupt", true, "\u{f05e}")
	ui.auto_interrupt:ToolTip("esp_auto_interrupt_tip")
	ui.combat_interrupt = g_save:Switch("esp_combat_interrupt", true, K.ICON_E)
	ui.combat_interrupt:ToolTip("esp_combat_interrupt_tip")

	ui.orbwalk = g_hnr:Switch("esp_orbwalk", true, "\u{f71c}")
	ui.orbwalk:ToolTip("esp_orbwalk_tip")

	ui.draw_enable = g_ind:Switch("esp_draw_enable", true, "\u{f06e}")
	ui.draw_enable:ToolTip("esp_draw_enable_tip")
	ui.hud_style = g_ind:Combo("esp_hud_style", { "esp_hs_minimal", "esp_hs_classic", "esp_hs_glow", "esp_hs_arcane" }, 1)
	ui.hud_style:Icon("\u{f53f}")
	ui.hud_style:ToolTip("esp_hud_style_tip")
	ui.hud_detail = g_ind:Combo("esp_hud_detail", { "esp_detail_plain", "esp_detail_compact", "esp_detail_training" }, 1)
	ui.hud_detail:Icon("\u{f05a}")
	ui.hud_detail:ToolTip("esp_hud_detail_tip")
	ui.draw_insec_arrow = g_ind:Switch("esp_draw_insec_arrow", true, K.ICON_Q)
	ui.draw_insec_arrow:ToolTip("esp_draw_insec_arrow_tip")
	ui.draw_e_ranges = g_ind:Switch("esp_draw_e_ranges", true, K.ICON_E)
	ui.draw_e_ranges:ToolTip("esp_draw_e_ranges_tip")
	ui.draw_e_ranges:Visible(false)
	ui.e_range_mode = g_ind:Combo("esp_e_range_mode", { "esp_e_range_off", "esp_e_range_auto", "esp_e_range_both", "esp_e_range_stone", "esp_e_range_ally" }, 0)
	ui.e_range_mode:Image(K.ICON_E)
	ui.e_range_mode:ToolTip("esp_e_range_mode_tip")
	ui.draw_keybinds = g_ind:Switch("esp_draw_keybinds", true, "\u{f11c}")
	ui.draw_keybinds:ToolTip("esp_draw_keybinds_tip")
	ui.hud_drag_mode = g_ind:Combo("esp_hud_drag_mode", { "esp_hud_drag_lock", "esp_hud_drag_ctrl", "esp_hud_drag_plain" }, 0)
	ui.hud_drag_mode:Icon("\u{f0b2}")
	ui.hud_drag_mode:ToolTip("esp_hud_drag_mode_tip")
	ui.hide_under_menu = g_ind:Switch("esp_hide_under_menu", true, "\u{f070}")
	ui.hide_under_menu:ToolTip("esp_hide_under_menu_tip")
	ui.last_attempt = g_ind:Button("esp_last_attempt", function() H.toggle_last_attempt() end)
	ui.last_attempt:Icon("\u{f1da}")
	ui.last_attempt:ToolTip("esp_last_attempt_tip")
	ui.inv_badges = g_ind:Switch("esp_inv_badges", true, "\u{f205}")
	ui.inv_badges:ToolTip("esp_inv_badges_tip")
	ui.inv_badge_ctrl = g_ind:Switch("esp_inv_badge_ctrl", true, "\u{f023}")
	ui.inv_badge_ctrl:ToolTip("esp_inv_badge_ctrl_tip")

	ui.upd_version_lbl = g_upd:Label("esp_upd_version", "\u{f05a}")
	ui.upd_version_lbl:ForceLocalization(string.format(L("esp_upd_version"), K.VERSION))
	ui.upd_status = g_upd:Label("esp_upd_status_lbl", "\u{f021}")
	ui.upd_mode = g_upd:Combo("esp_upd_mode", { "esp_upd_m_ask", "esp_upd_m_auto", "esp_upd_m_off" }, 0)
	ui.upd_mode:Icon("\u{f021}")
	ui.upd_mode:ToolTip("esp_upd_mode_tip")
	ui.upd_check = g_upd:Button("esp_upd_check", function() end)
	ui.upd_check:Icon("\u{f019}")
	ui.upd_check:ToolTip("esp_upd_check_tip")
	ui.upd_changelog = g_upd:Button("esp_upd_changelog", function() end)
	ui.upd_changelog:Icon("\u{f15c}")
	ui.upd_changelog:ToolTip("esp_upd_changelog_tip")
	ui.upd_reload = g_upd:Button("esp_upd_reload", function() end)
	ui.upd_reload:Icon("\u{f2f1}")
	ui.upd_reload:ToolTip("esp_upd_reload_tip")
	ui.upd_reload:Visible(false)
	if #K.UPD_MIRRORS == 0 then
		ui.upd_mode:Visible(false)
		ui.upd_check:Visible(false)
	end
end

local state = {
	upd = {
		st = "idle",
		latest = nil,
		err = nil,
		start_clock = os.clock(),
		busy_since = 0,
		next_tick = 0,
		last_tick = 0,
		first = true,
		reload_at = nil,
		pending_reload = false,
		force_reload = false,
		notified = nil,
		auto_shown = nil,
		last_lang = nil,
		last_mode = nil,
		checked_latest = false,
		dup_warn = nil,
		dup_reload_at = nil,
		layout_cache = nil,
		card_open = false,
		card_mode = "whatsnew",
		card_opened_at = 0,
		card_rect = nil,
		btns = {},
		mouse_down = false,
		remote_notes = nil,
		post_checked = false,
		scroll = 0,
		max_scroll = 0,
		req_id = 0,
		sb_rect = nil,
		sb_drag = nil,
		_dl_hb_at = 0,
		_stack_db_at = 0,
		_stack_db_h = 0,
		_stack_op_ep = 0,
	},
	ab = { owner = nil, q = nil, w = nil, e = nil, d = nil, f = nil, r = nil },
	trace = { last_key = "", last_at = -100 },
	keys_prev = { combo = false, insec = false, save = false, escape = false },
	suppress_sync = false,
	active_mode = nil,
	is_hero_active = false,
	binds_hero_sig = nil,
	last_sim_tick = nil,
	last_sim_now = nil,
	last_game_time = nil,
	was_in_combo = false,
	tips_lang = nil,
	tracks = {},
	stones = { list = {}, n = 0, scan_at = -100, pending = nil, lock_until = -100 },
	roll = { watching = false, manual = false, use_rock = false, reserve_override = nil, start_at = 0, launch_at = 0, aim_x = 0, aim_y = 0, dir_x = 0, dir_y = 0, max_dist = 800, rock_dist = 1600, radius = 160, target = nil, need_rock = false, rock_dropped = false, stop_sent_at = -100 },
	orders = { internal = false, last_notarget_at = -100, last_notarget_ab = nil, last_manual_at = -100, last_cast_lock = 0, last_move_at = -100, last_move_x = 0, last_move_y = 0 },
	combo = { target = nil, next_order_at = 0, cast_lock_until = 0, stone_burst_at = -100, stone_burst_x = 0, stone_burst_y = 0 },
	insec = { target = nil, vec_x = 0, vec_y = 0, land_x = 0, land_y = 0, label = "", ally = nil, selected_ally = nil, kicked_at = -100, kicked_target = nil, kicked_aghs = false, next_order_at = 0, cast_lock_until = 0, fountains = {} },
	mag = { next_check_at = 0, last_refresh_at = -100, tracked = {}, tracked_n = 0, buf_valid = {}, buf_mag = {}, buf_urgent = {}, buf_cands = {} },
	save = { target = nil, next_order_at = 0, cast_lock_until = 0 },
	escape = { next_order_at = 0, cast_lock_until = 0 },
	util = { next_order_at = 0, cast_lock_until = 0, tp_spots = {}, aegis_spots = {} },
	hud = { kb_x = nil, kb_y = nil, kb_rect = nil, kb_drag = nil },
	ms_cache = { dirty = true, ab = {}, items = {}, linken = {}, neutrals = {} },
}

local cfg = {}

local R = {
	font_b = nil,
	font_n = nil,
	imgs = {},
	tsz_cache = {},
	tsz_count = 0,
	theme_cache = nil,
	theme_last_at = -100,
	theme_next_at = -100,
	blur_ref = nil,
	panel_blur_strength = 0,
	panel_time = 0,
	panel_dt = 0.016,
	panel_prev_clk = nil,
	ring_cos = nil,
	ring_sin = nil,
	ring_sx = {},
	ring_sy = {},
	ring_vis = {},
	key_names = nil,
	kb_anim = {},
	inv_rects = {},
	inv_panels = {},
	inv_rects_at = -999,
	inv_rects_w = 0,
	inv_rects_h = 0,
	lower_hud_panel = nil,
	lower_hud_vis = nil,
	lower_hud_vis_at = -999,
	inv_badge_cache = nil,
	inv_badge_cache_at = -999,
	inv_badge_unit = nil,
	inv_hits = {},
	inv_lbl_cache = nil,
	inv_swallow_up = false,
	inv_last_at = -999,
	inv_last_w = nil,
	insec_prev = { at = -999, target = nil, land_x = 0, land_y = 0, label = "", is_aghs = false },
}

local function refresh_bind_names()
	ui.combo_key:Properties(L("esp_bind_combo_name"))
	ui.insec_key:Properties(L("esp_bind_insec_name"))
	ui.save_key:Properties(L("esp_bind_save_name"))
	ui.escape_key:Properties(L("esp_bind_escape_name"))
	ui.trade_key:Properties(L("esp_bind_trade_name"))
end

refresh_bind_names()
local lang_widget = Menu.Find("SettingsHidden", "", "", "", "Main", "Language")
if lang_widget and type(lang_widget.SetCallback) == "function" then
	lang_widget:SetCallback(function()
		refresh_bind_names()
		if ui.upd_version_lbl then
			ui.upd_version_lbl:ForceLocalization(string.format(L("esp_upd_version"), K.VERSION))
		end
	end)
end

local function refresh_disabled()
	local on = ui.enable:Get() == true
	local items_on = on and ui.items_enable:Get() == true
	local link_on = items_on and ui.linken_enable:Get() == true
	local neut_on = items_on and ui.neutrals_enable:Get() == true
	local draw_on = on and ui.draw_enable:Get() == true
	local badge_on = draw_on and ui.inv_badges:Get() == true

	ui.lbl_binds:Disabled(not on)
	ui.lbl_spells:Disabled(not on)
	ui.lbl_combo:Disabled(not on)
	ui.lbl_mag:Disabled(not on)
	ui.lbl_insec:Disabled(not on)
	ui.smart_entry:Disabled(not on)
	ui.entry_margin:Disabled(not on)
	ui.stone_chain:Disabled(not on)
	ui.shared_silence:Disabled(not on)
	ui.combat_interrupt:Disabled(not on)
	ui.mag_early_spread:Disabled(not on)
	ui.mag_early_min:Disabled(not on)
	ui.smart_landing:Disabled(not on)
	ui.trade_return:Disabled(not on)
	ui.creep_hint:Disabled(not draw_on)
	ui.distiller_pct:Disabled(not items_on)
	ui.hud_detail:Disabled(not draw_on)
	ui.last_attempt:Visible(ui.debug_trace:Get() == true)
	ui.last_attempt:Disabled(not draw_on)
	ui.hud_drag_mode:Disabled(not draw_on or not ui.draw_keybinds:Get())
	ui.trade_key:Disabled(not on)
	ui.role_preset:Disabled(not on)
	ui.two_keys:Disabled(not on)
	ui.apply_preset:Disabled(not on)
	ui.restore_preset:Disabled(not on)
	ui.repair_preset:Disabled(not on)
	ui.debug_trace:Disabled(not on)
	ui.combo_key:Disabled(not on)
	ui.insec_key:Disabled(not on)
	ui.save_key:Disabled(not on)
	ui.escape_key:Disabled(not on)

	ui.combo_abilities:Disabled(not on)
	ui.stone_reserve:Disabled(not on)
	ui.stone_burst_f:Disabled(not on)
	ui.manual_assist:Disabled(not on)
	ui.manual_w:Disabled(not on or not ui.manual_assist:Get())

	ui.lbl_items_usage:Disabled(not on)
	ui.lbl_team_items:Disabled(not on)
	ui.lbl_items_cond:Disabled(not on)
	ui.lbl_linken:Disabled(not on)
	ui.items_enable:Disabled(not on)
	ui.bkb_distance:Disabled(not items_on)
	ui.bloodstone_hp:Disabled(not items_on)
	ui.blade_mail_hp:Disabled(not items_on)
	ui.grenade_hp:Disabled(not items_on)
	ui.team_pipe:Disabled(not items_on)
	ui.team_crimson:Disabled(not items_on)
	ui.team_greaves:Disabled(not items_on)
	ui.team_bearing:Disabled(not items_on)
	ui.team_shivas:Disabled(not items_on)
	ui.distiller_ally:Disabled(not items_on)
	ui.combo_items:Disabled(not items_on)
	ui.linken_enable:Disabled(not on)
	ui.linken_items:Disabled(not link_on)
	ui.reflect_safe:Disabled(not on)
	ui.neutrals_enable:Disabled(not items_on)
	ui.neutral_items:Disabled(not neut_on)

	ui.play_style:Disabled(not on)
	ui.combo_mode:Disabled(not on)
	ui.target_mode:Disabled(not on)
	ui.chain_cc:Disabled(not on)
	ui.single_stone_eco:Disabled(not on)
	ui.roll_cast_guard:Disabled(not on)
	ui.roll_late_stone:Disabled(not on)
	ui.cross_silence:Disabled(not on)
	ui.orbwalk:Disabled(not on)
	ui.cursor_radius:Disabled(not on)

	ui.mag_mode:Disabled(not on)
	ui.mag_skip_bkb:Disabled(not on)
	ui.mag_spread_group:Disabled(not on)

	ui.insec_vector:Disabled(not on)
	ui.insec_use_aghs:Disabled(not on)
	ui.insec_use_blink:Disabled(not items_on)
	ui.insec_silence_after:Disabled(not on)
	ui.insec_protect_ranged:Disabled(not on)
	ui.insec_ally_prio:Disabled(not on)

	ui.save_auto:Disabled(not on)
	ui.save_mode:Disabled(not on)
	ui.save_blink:Disabled(not items_on)
	ui.save_roll:Disabled(not on)
	ui.save_allow_q:Disabled(not on)
	ui.save_allow_aghs:Disabled(not on)
	ui.escape_kick_blocker:Disabled(not on)
	ui.escape_dir:Disabled(not on)
	ui.escape_items:Disabled(not items_on)
	ui.escape_eul_hp:Disabled(not items_on)
	ui.timed_stasis:Disabled(not on)
	ui.auto_interrupt:Disabled(not on)

	ui.draw_enable:Disabled(not on)
	ui.hud_style:Disabled(not draw_on)
	ui.target_marker:Disabled(not draw_on)
	ui.draw_insec_arrow:Disabled(not draw_on)
	ui.e_range_mode:Disabled(not draw_on)
	ui.draw_keybinds:Disabled(not draw_on)
	ui.hide_under_menu:Disabled(not draw_on)
	ui.inv_badges:Disabled(not draw_on)
	ui.inv_badge_ctrl:Disabled(not badge_on)

	state.binds_hero_sig = nil
	if H.sync_cfg then
		H.sync_cfg()
	end
end

function H.clamp(v, lo, hi)
	if v < lo then return lo end
	if v > hi then return hi end
	return v
end

function H.dist2d_xy(x1, y1, x2, y2)
	local dx = x1 - x2
	local dy = y1 - y2
	return math.sqrt(dx * dx + dy * dy)
end

function H.heroes()
	if state.frame_in_update and state.frame_heroes then return state.frame_heroes end
	local all = (Heroes and type(Heroes.GetAll) == "function") and Heroes.GetAll() or nil
	if not all then all = K.EMPTY_HEROES end
	if state.frame_in_update then state.frame_heroes = all end
	return all
end

function H.get_xyz(ent)
	if not ent or not Entity or not Entity.IsEntity(ent) then
		return nil, nil, nil
	end
	if type(Entity.GetAbsOriginXYZ) == "function" then
		local x, y, z = Entity.GetAbsOriginXYZ(ent)
		if x ~= nil and y ~= nil then
			return x, y, z or 0
		end
	end
	local pos = Entity.GetAbsOrigin(ent)
	if pos then
		return pos.x, pos.y, pos.z or 0
	end
	return nil, nil, nil
end

function H.trace(act, tgt, res, why, now, details)
	if not cfg.debug_trace then
		return
	end
	local ts = tonumber(now) or 0
	local a = tostring(act or "none")
	local t = tostring(tgt or "none")
	local r = res == "CAST" and "SENT" or tostring(res or "SKIP")
	local w = tostring(why or "none")
	local attempt = state.hud.attempt and state.hud.attempt.id or 0
	local key = attempt .. "|" .. a .. "|" .. t .. "|" .. r .. "|" .. w
	local tr = state.trace
	if r == "SKIP" and tr.last_key == key and ts >= tr.last_at and ts - tr.last_at < 1.5 then
		return
	end
	tr.last_key = key
	tr.last_at = ts
	if Log and type(Log.Write) == "function" then
		local me = Heroes and Heroes.GetLocal and Heroes.GetLocal()
		local meta = ""
		if me and Entity.IsEntity(me) and Entity.IsAlive(me) and NPC.GetUnitName(me) == K.HERO_NAME then
			local d = state.ab.owner == me and state.ab.d
			local charges = d and Entity.IsEntity(d) and Ability.GetCurrentCharges(d) or -1
			meta = string.format(" hp=%.0f mana=%.0f d=%.0f ping_ms=%.0f", Entity.GetHealth(me) or 0, NPC.GetMana(me) or 0, charges, H.get_ping() * 1000)
			if a == "roll_result" then
				local rm, w_ab = state.roll, state.ab.w
				local cd = w_ab and Entity.IsEntity(w_ab) and Ability.GetCooldown and Ability.GetCooldown(w_ab) or -1
				meta = meta .. string.format(" phase=%d moving=%d rock=%d cd=%.2f", rm.saw_phase and 1 or 0, rm.moving and 1 or 0, rm.rock_dropped and 1 or 0, cd)
			end
		end
		Log.Write(string.format("[%s][TRACE] t=%.2f attempt=%d order=%d act=%s tgt=%s res=%s why=%s mode=%s%s", K.SCRIPT_TITLE, ts, attempt, state.orders.serial or 0, a, t, r, w, state.active_mode or "IDLE", meta .. (details or "")))
	end
end

function H.get_bool_widget(w, default_val)
	if not w or type(w.Get) ~= "function" then
		return default_val
	end
	local v = w:Get()
	if v == nil then
		return default_val
	end
	return v == true
end

function H.get_num_widget(w, default_val)
	if not w or type(w.Get) ~= "function" then
		return default_val
	end
	local v = w:Get()
	if type(v) ~= "number" then
		return default_val
	end
	return v
end

function H.invalidate_ms_cache()
	if state and state.ms_cache then
		state.ms_cache.dirty = true
	end
	if R then
		R.inv_badge_cache_at = -999
	end
end

function H.offense_reserve()
	return math.max(cfg.stone_reserve or 0, cfg.play_style or 0)
end

function H.entry_caution()
	local margin = H.clamp(cfg.entry_margin or 0, 0, 100)
	return margin + (100 - margin) * (cfg.play_style or 0) * 0.35
end

function H.sync_cfg()
	if state.suppress_sync then
		return
	end
	cfg.enable = H.get_bool_widget(ui.enable, true)
	local style = H.get_num_widget(ui.play_style, 0)
	cfg.play_style = (style == 1 or style == 2) and style or 0
	cfg.smart_entry = H.get_bool_widget(ui.smart_entry, true)
	cfg.entry_margin = H.get_num_widget(ui.entry_margin, 0)
	cfg.two_keys = H.get_bool_widget(ui.two_keys, true)
	cfg.stone_chain = H.get_bool_widget(ui.stone_chain, true)
	cfg.shared_silence = H.get_bool_widget(ui.shared_silence, true)
	cfg.combat_interrupt = H.get_bool_widget(ui.combat_interrupt, true)
	cfg.mag_early_spread = H.get_bool_widget(ui.mag_early_spread, true)
	cfg.mag_early_min = H.get_num_widget(ui.mag_early_min, 1)
	cfg.smart_landing = H.get_bool_widget(ui.smart_landing, true)
	cfg.trade_return = H.get_bool_widget(ui.trade_return, true)
	cfg.creep_hint = H.get_bool_widget(ui.creep_hint, false)
	cfg.distiller_pct = H.get_num_widget(ui.distiller_pct, 45)
	cfg.hud_detail = H.get_num_widget(ui.hud_detail, 1)
	cfg.debug_trace = H.get_bool_widget(ui.debug_trace, false)
	cfg.role_preset = H.get_num_widget(ui.role_preset, 0)
	cfg.stone_reserve = H.get_num_widget(ui.stone_reserve, 0)
	cfg.stone_burst_f = H.get_bool_widget(ui.stone_burst_f, true)
	cfg.manual_assist = H.get_bool_widget(ui.manual_assist, true)
	local manual_w = H.get_num_widget(ui.manual_w, 2)
	cfg.manual_w = (manual_w == 0 or manual_w == 1) and manual_w or 2

	cfg.items_enable = H.get_bool_widget(ui.items_enable, true)
	cfg.bkb_distance = H.get_num_widget(ui.bkb_distance, 580)
	cfg.bloodstone_hp = H.get_num_widget(ui.bloodstone_hp, 90) * 0.01
	cfg.blade_mail_hp = H.get_num_widget(ui.blade_mail_hp, 100) * 0.01
	cfg.team_pipe = H.get_num_widget(ui.team_pipe, 1)
	cfg.team_crimson = H.get_num_widget(ui.team_crimson, 1)
	cfg.team_greaves = H.get_num_widget(ui.team_greaves, 2)
	cfg.team_bearing = H.get_num_widget(ui.team_bearing, 2)
	cfg.team_shivas = H.get_num_widget(ui.team_shivas, 1)
	cfg.grenade_hp = H.get_num_widget(ui.grenade_hp, 250)
	cfg.distiller_ally = H.get_bool_widget(ui.distiller_ally, false)
	cfg.linken_enable = H.get_bool_widget(ui.linken_enable, true)
	cfg.reflect_safe = H.get_bool_widget(ui.reflect_safe, true)
	cfg.neutrals_enable = H.get_bool_widget(ui.neutrals_enable, true)

	cfg.target_mode = H.get_num_widget(ui.target_mode, 0) == 1 and 1 or 0
	local save_mode = H.get_num_widget(ui.save_mode, 0)
	cfg.save_mode = (save_mode == 1 or save_mode == 2) and save_mode or 0
	cfg.combo_mode = H.get_num_widget(ui.combo_mode, 0)
	if cfg.combo_mode < 0 or cfg.combo_mode > 2 then cfg.combo_mode = 0 end
	cfg.chain_cc = H.get_bool_widget(ui.chain_cc, true)
	cfg.single_stone_eco = H.get_bool_widget(ui.single_stone_eco, true)
	cfg.stone_chain = cfg.stone_chain and cfg.single_stone_eco
	cfg.roll_cast_guard = H.get_bool_widget(ui.roll_cast_guard, true)
	cfg.roll_late_stone = H.get_bool_widget(ui.roll_late_stone, true)
	cfg.cross_silence = H.get_bool_widget(ui.cross_silence, true)
	cfg.orbwalk = H.get_bool_widget(ui.orbwalk, true)
	cfg.cursor_radius = H.get_num_widget(ui.cursor_radius, 700)

	cfg.mag_mode = H.get_num_widget(ui.mag_mode, 0)
	cfg.mag_skip_bkb = H.get_bool_widget(ui.mag_skip_bkb, true)
	cfg.mag_spread_group = H.get_bool_widget(ui.mag_spread_group, true)

	cfg.insec_vector = H.get_num_widget(ui.insec_vector, 0)
	cfg.insec_use_aghs = H.get_bool_widget(ui.insec_use_aghs, true)
	cfg.insec_use_blink = H.get_bool_widget(ui.insec_use_blink, true)
	cfg.insec_silence_after = H.get_bool_widget(ui.insec_silence_after, true)
	cfg.insec_protect_ranged = H.get_bool_widget(ui.insec_protect_ranged, true)
	cfg.insec_ally_prio = H.get_num_widget(ui.insec_ally_prio, 0)

	cfg.save_auto = H.get_bool_widget(ui.save_auto, false)
	cfg.save_blink = H.get_bool_widget(ui.save_blink, true)
	cfg.save_roll = H.get_bool_widget(ui.save_roll, true)
	cfg.save_allow_q = H.get_bool_widget(ui.save_allow_q, true)
	cfg.save_allow_aghs = H.get_bool_widget(ui.save_allow_aghs, true)
	cfg.escape_kick_blocker = H.get_bool_widget(ui.escape_kick_blocker, true)
	cfg.escape_dir = H.get_num_widget(ui.escape_dir, 0)
	cfg.escape_eul_hp = H.get_num_widget(ui.escape_eul_hp, 22) * 0.01
	cfg.timed_stasis = H.get_bool_widget(ui.timed_stasis, true)
	cfg.auto_interrupt = H.get_bool_widget(ui.auto_interrupt, true)

	cfg.draw_enable = H.get_bool_widget(ui.draw_enable, true)
	cfg.hud_style = H.get_num_widget(ui.hud_style, 1)
	cfg.target_marker = H.get_bool_widget(ui.target_marker, true)
	cfg.draw_insec_arrow = H.get_bool_widget(ui.draw_insec_arrow, true)
	cfg.e_range_mode = H.get_num_widget(ui.e_range_mode, 0)
	cfg.draw_e_ranges = cfg.e_range_mode > 0
	cfg.hud_drag_mode = H.get_num_widget(ui.hud_drag_mode, 0)
	if not cfg.debug_trace then state.hud.inspect = nil end
	cfg.draw_keybinds = H.get_bool_widget(ui.draw_keybinds, true)
	cfg.hide_under_menu = H.get_bool_widget(ui.hide_under_menu, true)
	cfg.inv_badges = H.get_bool_widget(ui.inv_badges, true)
	cfg.inv_badge_ctrl = H.get_bool_widget(ui.inv_badge_ctrl, true)
	H.invalidate_ms_cache()

	if H.sync_hero_binds and Heroes and type(Heroes.GetLocal) == "function" then
		H.sync_hero_binds(Heroes.GetLocal())
	end
end

function H.preset_bits(value)
	local parts, n = {}, 0
	local function bit(w, key)
		n = n + 1
		local current
		if key then current = w:Get(key) else current = w:Get() end
		if value then
			local v = value:sub(n, n) == "1"
			if current ~= v then
				if key then w:Set(key, v) else w:Set(v) end
			end
		else
			parts[n] = current and "1" or "0"
		end
	end
	for _, k in ipairs(K.SNAPSHOT_SWITCHES) do bit(ui[k]) end
	for _, entry in ipairs(K.MS_DEFAULTS.abilities) do bit(ui.combo_abilities, entry[1]) end
	for _, name in ipairs(K.SNAPSHOT_ITEMS) do bit(ui.combo_items, name) end
	if value then
		ui.mag_early_min:Set(tonumber(value:sub(-1)))
		H.invalidate_ms_cache()
	else
		return table.concat(parts) .. tostring(math.floor(ui.mag_early_min:Get()))
	end
end

function H.preset_bit_count()
	return #K.SNAPSHOT_SWITCHES + #K.MS_DEFAULTS.abilities + #K.SNAPSHOT_ITEMS + 1
end

function H.pack_preset_snapshot(extended)
	local fields = K.PRESET_FIELDS
	local parts = {}
	for i = 1, #fields do
		local key = fields[i]
		local w = ui[key]
		if not w or type(w.Get) ~= "function" then
			return nil
		end
		local v = w:Get()
		if type(v) == "boolean" then
			parts[i] = v and "1" or "0"
		elseif type(v) == "number" then
			parts[i] = tostring(math.floor(v))
		else
			return nil
		end
	end
	return table.concat(parts, ",") .. (extended and ("|R1|" .. H.preset_bits()) or "")
end

function H.unpack_preset_snapshot(raw)
	if type(raw) ~= "string" or raw == "" or #raw > 256 then
		return nil
	end
	local fields = K.PRESET_FIELDS
	local ref = K.ROLE_PRESETS[0]
	local out = {}
	if raw:find("|", 1, true) then
		local base, bits = raw:match("^([%d,]+)|R1|([01]+[1-4])$")
		if not base or #bits ~= H.preset_bit_count() then return nil end
		out.bits = bits
		raw = base
	end
	local idx = 0
	for tok in (raw .. ","):gmatch("([^,]*),") do
		idx = idx + 1
		local key = fields[idx]
		if not key then
			return nil
		end
		local rtype = type(ref[key])
		if rtype == "boolean" then
			if tok ~= "0" and tok ~= "1" then
				return nil
			end
			out[key] = (tok == "1")
		elseif rtype == "number" then
			if not tok:match("^%d+$") then
				return nil
			end
			local n = tonumber(tok)
			local max = key == "stone_reserve" and 6 or 3
			if not n or n < 0 or n > max then return nil end
			out[key] = (key == "combo_mode" and n == 3) and 0 or n
		else
			return nil
		end
	end
	if idx ~= #fields then
		return nil
	end
	return out
end

function H.preset_status(failed)
	local raw = H.upd_kv_get("preset_backup", "")
	local valid = H.unpack_preset_snapshot(raw) ~= nil
	ui.restore_preset:Visible(valid)
	ui.repair_preset:Visible(not valid and raw ~= "")
	ui.preset_error:Visible(failed == true)
end

function H.repair_role_preset()
	local raw = H.upd_kv_get("preset_backup", "")
	local before = H.pack_preset_snapshot()
	if type(raw) ~= "string" or raw == "" or H.unpack_preset_snapshot(raw) or not H.unpack_preset_snapshot(before) then return false end
	for i = 1, 8 do
		local key = "preset_unreadable_" .. i
		local prev = H.upd_kv_get(key, "")
		if prev == "" or prev == raw then
			if prev == "" then H.upd_kv_set(key, raw) end
			if H.upd_kv_get(key, "") ~= raw or H.upd_kv_get("preset_backup", "") ~= raw then return false end
			H.upd_kv_set("preset_backup", before)
			return H.upd_kv_get("preset_backup", "") == before
		end
	end
	return false
end

function H.apply_role_preset(idx)
	local preset = K.ROLE_PRESETS[idx]
	if not preset then
		return false
	end
	local fields = K.PRESET_FIELDS
	local changed = false
	for i = 1, #fields do
		local key = fields[i]
		local w = ui[key]
		if w and type(w.Get) == "function" and w:Get() ~= preset[key] then
			changed = true
			break
		end
	end
	if not changed then
		return false, "same"
	end
	local before = H.pack_preset_snapshot()
	if not before then return false end
	local saved = H.upd_kv_get("preset_backup", "")
	local previous = H.unpack_preset_snapshot(saved)
	if saved ~= "" and not previous then return false end
	if saved == "" then
		local wanted = before
		H.upd_kv_set("preset_backup", wanted)
		saved = H.upd_kv_get("preset_backup", "")
		if saved ~= wanted then return false end
	end
	if not H.unpack_preset_snapshot(saved) then return false end
	if ui.restore_preset and H.unpack_preset_snapshot(H.upd_kv_get("preset_backup", "")) then
		ui.restore_preset:Visible(true)
	end
	state.suppress_sync = true
	for i = 1, #fields do
		local key = fields[i]
		local w = ui[key]
		if w and type(w.Set) == "function" and w:Get() ~= preset[key] then
			w:Set(preset[key])
		end
	end
	state.suppress_sync = false
	refresh_disabled()
	for i = 1, #fields do
		local key = fields[i]
		if ui[key]:Get() ~= preset[key] then
			return false
		end
	end
	return true
end

function H.restore_role_preset()
	local raw = H.upd_kv_get("preset_backup", "")
	local snap = H.unpack_preset_snapshot(raw)
	if not snap then
		if ui.restore_preset then
			ui.restore_preset:Visible(false)
		end
		return false
	end
	local fields = K.PRESET_FIELDS
	state.suppress_sync = true
	for i = 1, #fields do
		local key = fields[i]
		local w = ui[key]
		if w and type(w.Set) == "function" and w:Get() ~= snap[key] then
			w:Set(snap[key])
		end
	end
	if snap.bits then H.preset_bits(snap.bits) end
	state.suppress_sync = false
	refresh_disabled()
	local expected = raw:gsub("^3,", "0,")
	if H.pack_preset_snapshot(snap.bits ~= nil) ~= expected then return false end
	H.upd_kv_set("preset_backup", nil)
	if H.upd_kv_get("preset_backup", "") ~= "" then return false end
	if ui.restore_preset then
		ui.restore_preset:Visible(false)
	end
	return true
end

function H.refresh_neutral_tips()
	if not ui.neutral_items or type(ui.neutral_items.UpdateToolTips) ~= "function" then
		return
	end
	local lang = localization.GetLanguage()
	if state.tips_lang == lang then
		return
	end
	state.tips_lang = lang
	local tips = {}
	local list = K.MS_DEFAULTS.neutral_items
	for i = 1, #list do
		local id = list[i][1]
		tips[id] = L("esp_nt_" .. id:sub(6))
	end
	ui.neutral_items:UpdateToolTips(tips)
end

function H.reset_match_state()
	if H.reset_hud_attempt then H.reset_hud_attempt() end
	state.frame_in_update, state.frame_heroes, state.frame_now = false, nil, nil
	state.cc_cache, state.trade, state.creep_hint = nil, nil, nil
	state.orders.cancelled, state.orders.cancelled_at = false, nil
	state.orders.last_attack, state.orders.attack_at, state.orders.serial = nil, nil, 0
	state.orders.pop, state.orders.ethereal, state.orders.urn_until = nil, nil, nil
	state.orders.item_sent = nil
	state.combo.chain, state.keys_prev.trade = nil, false
	state.util.interrupt, state.util.peel = nil, nil
	state.roll.review, state.roll.mode, state.insec.intercept, state.trade_latched = nil, nil, nil, false
	state.auto_action, state.auto_target, state.auto_blocked = nil, nil, nil
	state.roll.owner, state.roll.event, state.roll.hit, state.roll.blocker, state.roll.result = nil, nil, nil, nil, nil
	state.util.last_channel, state.util.landing_hero, state.mag.early_at = nil, nil, nil
	state.util.landing_at = nil
	state.last_user_input_at = nil
	R.vis_press = nil
	state.is_hero_active = false
	state.was_in_combo = false
	state.active_mode = nil
	state.last_sim_tick = nil
	state.last_sim_now = nil
	state.motion, state.creep_hint_at, state.cc_at, state.block_mag_order = nil, nil, nil, false
	state.last_track_time = nil
	state.last_game_time = nil
	state.binds_hero_sig = nil
	state.ab.owner = nil
	state.ab.q = nil
	state.ab.w = nil
	state.ab.e = nil
	state.ab.d = nil
	state.ab.f = nil
	state.ab.r = nil
	state.trace.last_key = ""
	state.trace.last_at = -100
	state.keys_prev.combo = false
	state.keys_prev.insec = false
	state.keys_prev.save = false
	state.keys_prev.escape = false
	state.tracks = {}
	state.stones.list = {}
	state.stones.n = 0
	state.stones.scan_at = -100
	state.stones.pending = nil
	state.stones.lock_until = -100
	state.roll.watching = false
	state.roll.manual = false
	state.roll.use_rock = false
	state.roll.reserve_override = nil
	state.roll.start_at = 0
	state.roll.launch_at = 0
	state.roll.aim_x = 0
	state.roll.aim_y = 0
	state.roll.dir_x = 0
	state.roll.dir_y = 0
	state.roll.max_dist = K.ROLL_DEFAULT_DIST
	state.roll.rock_dist = K.ROLL_DEFAULT_DIST * K.ROLL_DEFAULT_ROCK_MULT
	state.roll.radius = K.ROLL_DEFAULT_RADIUS
	state.roll.target = nil
	state.roll.need_rock = false
	state.roll.rock_dropped = false
	state.roll.stop_sent_at = -100
	state.orders.internal = false
	state.orders.controls, state.combo.chase, state.combo.align, state.combo.pull = nil, nil, nil, nil
	state.orders.passive, state.orders.combo_priority, state.orders.wait, state.orders.start = nil, nil, nil, nil
	state.orders.last_ready, state.orders.last_charges, state.orders.last_instant = nil, nil, nil
	state.orders.external, state.orders.observed, state.orders.ext_logged, state.orders.urn_until = nil, nil, nil, nil
	state.combo.q_rock_until, state.combo.close_drop, state.frame_fight = nil, nil, nil
	state.insec.auto_kick, state.util.zones = nil, nil
	state.insec.kidnap, state.insec.manual_f, state.insec.follow = nil, nil, nil
	state.combo.blink, state.combo.blink_entry = nil, nil
	state.combo.e_sent_at, state.combo.e_sent_until = nil, nil
	state.insec.auto_used, state.insec.align, state.insec.r_before_kick = nil, nil, nil
	state.orders.last_notarget_at = -100
	state.orders.last_notarget_ab = nil
	state.orders.q_input, state.save.grab_target, state.util.check_interrupt = nil, nil, nil
	state.orders.revision, state.util.grip_done, state.util.last_revision = 0, nil, nil
	state.orders.last_manual_at = -100
	state.orders.idle_move, state.orders.override_at, state.orders.override_why, state.orders.grip_move = nil, nil, nil, nil
	state.orders.last_cast_lock = 0
	state.orders.last_move_at = -100
	state.orders.last_move_x = 0
	state.orders.last_move_y = 0
	state.combo.target, state.combo.focus = nil, nil
	state.combo.next_order_at = 0
	state.combo.cast_lock_until = 0
	state.combo.stone_burst_at = -100
	state.combo.stone_burst_x = 0
	state.combo.stone_burst_y = 0
	state.insec.target = nil
	state.insec.vec_x = 0
	state.insec.vec_y = 0
	state.insec.land_x = 0
	state.insec.land_y = 0
	state.insec.label = ""
	state.insec.ally = nil
	state.insec.selected_ally = nil
	state.insec.kicked_at = -100
	state.insec.kicked_target = nil
	state.insec.kicked_aghs = false
	state.insec.next_order_at = 0
	state.insec.cast_lock_until = 0
	state.insec.fountains = {}
	state.mag.next_check_at = 0
	state.mag.last_refresh_at = -100
	state.mag.attempts, state.mag.fresh_stones = nil, nil
	state.mag.tracked = {}
	state.mag.tracked_n = 0
	state.mag.buf_valid = {}
	state.mag.buf_mag = {}
	state.mag.buf_urgent = {}
	state.mag.buf_cands = {}
	state.mag.buf_self = nil
	state.save.entry, state.save.entered, state.save.grab_x, state.save.grab_y = nil, nil, nil, nil
	state.save.hole_caster, state.save.hole_at = nil, nil
	state.save.target, state.save.shield, state.save.effect, state.save.hooks = nil, nil, nil, nil
	state.save.walk_to, state.save.duel_target, state.save.failed_f = nil, nil, nil
	state.save.preserve, state.save.manual_pick, state.save.manual_done = nil, nil, nil
	state.save.watch, state.save.fresh_hook = nil, nil
	state.save.pressure, state.save.shots = nil, nil
	state.save.skip_tgt, state.save.skip_key, state.save.skip_at = nil, nil, nil
	state.save.next_order_at = 0
	state.save.cast_lock_until = 0
	state.escape = { next_order_at = 0, cast_lock_until = 0 }
	state.util.next_order_at = 0
	state.util.cast_lock_until = 0
	state.util.tp_spots = {}
	state.util.aegis_spots = {}
	state.hud.kb_rect = nil
	state.hud.kb_drag = nil
	state.ms_cache.dirty = true
	R.tsz_cache = {}
	R.tsz_count = 0
	R.status_text = nil
	R.theme_cache = nil
	R.theme_last_at = -100
	R.theme_next_at = -100
	R.blur_ref = nil
	R.inv_hits = {}
	R.inv_panels = {}
	R.inv_rects = {}
	R.inv_badge_cache = nil
	R.inv_badge_cache_at = -999
	R.inv_badge_unit = nil
	R.inv_swallow_up = false
	R.inv_last_at = -999
	R.inv_last_w = nil
	R.inv_rects_at = -999
	R.lower_hud_panel = nil
	R.lower_hud_vis = nil
	R.insec_prev.target = nil
	R.insec_prev.at = -999
	if H.sync_hero_binds then
		H.sync_hero_binds(nil)
	end
end

do
	local cb_refresh = function()
		if not state.suppress_sync then
			refresh_disabled()
		end
	end
	local cb_sync = function()
		if not state.suppress_sync then
			H.sync_cfg()
		end
	end
	local refresh_widgets = {
		ui.two_keys,
		ui.smart_entry,
		ui.entry_margin,
		ui.single_stone_eco,
		ui.stone_chain,
		ui.shared_silence,
		ui.combat_interrupt,
		ui.mag_early_spread,
		ui.mag_early_min,
		ui.smart_landing,
		ui.trade_return,
		ui.creep_hint,
		ui.distiller_pct,
		ui.hud_detail,
		ui.debug_trace,
		ui.play_style,
		ui.combo_mode,
		ui.target_mode,
		ui.save_mode,
		ui.manual_assist,
		ui.auto_interrupt,
		ui.distiller_ally,
		ui.mag_spread_group,
		ui.insec_vector,
		ui.enable,
		ui.items_enable,
		ui.linken_enable,
		ui.neutrals_enable,
		ui.mag_mode,
		ui.draw_enable,
		ui.inv_badges,
		ui.draw_keybinds,
	}
	for i = 1, #refresh_widgets do
		local w = refresh_widgets[i]
		if w and type(w.SetCallback) == "function" then
			w:SetCallback(cb_refresh)
		end
	end
	local sync_widgets = {
		ui.role_preset,
		ui.stone_reserve,
		ui.stone_burst_f,
		ui.manual_w,
		ui.grenade_hp,
		ui.bkb_distance,
		ui.bloodstone_hp,
		ui.blade_mail_hp,
		ui.team_pipe,
		ui.team_crimson,
		ui.team_greaves,
		ui.team_bearing,
		ui.team_shivas,
		ui.reflect_safe,
		ui.chain_cc,
		ui.roll_cast_guard,
		ui.roll_late_stone,
		ui.cross_silence,
		ui.orbwalk,
		ui.cursor_radius,
		ui.mag_skip_bkb,
		ui.insec_use_aghs,
		ui.insec_use_blink,
		ui.insec_silence_after,
		ui.insec_protect_ranged,
		ui.insec_ally_prio,
		ui.save_auto,
		ui.save_blink,
		ui.save_roll,
		ui.save_allow_q,
		ui.save_allow_aghs,
		ui.escape_kick_blocker,
		ui.escape_dir,
		ui.escape_eul_hp,
		ui.timed_stasis,
		ui.hud_style,
		ui.target_marker,
		ui.draw_insec_arrow,
		ui.e_range_mode,
		ui.hud_drag_mode,
		ui.hide_under_menu,
		ui.inv_badge_ctrl,
	}
	for i = 1, #sync_widgets do
		local w = sync_widgets[i]
		if w and type(w.SetCallback) == "function" then
			w:SetCallback(cb_sync)
		end
	end
	local cb_ms = function()
		if not state.suppress_sync then
			H.invalidate_ms_cache()
			refresh_disabled()
		end
	end
	local ms_widgets = {
		ui.combo_abilities,
		ui.combo_items,
		ui.linken_items,
		ui.escape_items,
		ui.neutral_items,
	}
	for i = 1, #ms_widgets do
		local w = ms_widgets[i]
		if w and type(w.SetCallback) == "function" then
			w:SetCallback(cb_ms)
		end
	end
	if ui.apply_preset and type(ui.apply_preset.SetCallback) == "function" then
		ui.apply_preset:SetCallback(function()
			local ok, why = H.apply_role_preset(H.get_num_widget(ui.role_preset, 0))
			H.preset_status(not ok and why ~= "same")
		end)
	end
	if ui.restore_preset and type(ui.restore_preset.SetCallback) == "function" then
		H.preset_status(false)
		ui.restore_preset:SetCallback(function()
			H.preset_status(not H.restore_role_preset())
		end)
		ui.repair_preset:SetCallback(function()
			H.preset_status(not H.repair_role_preset())
		end)
	end
end

refresh_disabled()
H.sync_cfg()
H.refresh_neutral_tips()

do
	local zones_by_name = {
		enigma_blackhole = "hole", enigma_blackhole_ti5 = "hole", rubick_blackhole = "hole",
		faceless_void_chronosphere = "chrono", fv_chronosphere_aeons = "chrono",
		faceless_void_arcana_chronosphere = "chrono", faceless_void_arcana_chronosphere_v2 = "chrono",
		faceless_void_arcana_chronosphere_combined = "chrono", faceless_void_arcana_chronosphere_combined_v2 = "chrono",
		rubick_faceless_void_chronosphere = "chrono",
	}

	function H.zone_particle(data)
		if not data or data.index == nil then return end
		local zones = state.util.zones
		if zones and zones[data.index] then H.zone_destroy(data.index) end
		local name = data.name
		if type(name) ~= "string" or name == "" then name = data.fullName end
		if type(name) ~= "string" then return end
		if not name:find("chrono", 1, true) and not name:find("blackhole", 1, true) then return end
		local key = name:match("([^/]+)$")
		local kind = key and zones_by_name[key:gsub("%.vpcf_c$", ""):gsub("%.vpcf$", "")]
		if not kind then return end
		local me = Heroes.GetLocal()
		if not me or not Entity.IsEntity(me) then return end
		local owner = data.entity
		local known = owner and Entity.IsEntity(owner) and Entity.IsHero(owner)
		if kind == "hole" and known and Entity.GetTeamNum(owner) == Entity.GetTeamNum(me) then return end
		local t = GameRules.GetGameTime()
		local ability = known and NPC.GetAbility(owner, kind == "hole" and "enigma_black_hole" or "faceless_void_chronosphere")
		local radius = kind == "hole" and 420 or 625
		if ability and Entity.IsAbility(ability) then
			radius = math.max(radius, H.ab_val(ability, "radius", radius))
		end
		local rec = { kind = kind, born = t, expires = t + (kind == "hole" and 4.25 or 5.0), radius = radius }
		zones = state.util.zones or {}
		for i, v in pairs(zones) do
			if t >= v.expires or t < v.born then zones[i] = nil end
		end
		zones[data.index] = rec
		state.util.zones = zones
		if data.position and data.position.x and data.position.y then
			rec.x, rec.y = data.position.x, data.position.y
		end
	end

	function H.zone_update(data)
		local zones = state.util.zones
		if not zones or not data or not data.index then return end
		local rec = zones[data.index]
		if not rec then return end
		local p = data.position
		if not p or type(p.x) ~= "number" or type(p.y) ~= "number" then return end
		if data.controlPoint == 0 then
			rec.x, rec.y = p.x, p.y
		elseif data.controlPoint == 1 and rec.kind == "chrono" and p.x >= 500 and p.x <= 1200 then
			rec.radius = p.x
		end
	end

	function H.zone_destroy(index)
		local zones = state.util.zones
		if zones and index and zones[index] then
			zones[index] = nil
			if not next(zones) then state.util.zones = nil end
		end
	end

	function H.entry_blocked(me, x, y, blink, now, origin_x, origin_y)
		local zones = state.util.zones
		if not zones or not x or not y then return false end
		local mx, my = origin_x, origin_y
		if not mx then mx, my = H.get_xyz(me) end
		if not mx then return false end
		now = now or GameRules.GetGameTime()
		for i, z in pairs(zones) do
			if now < z.born or now >= z.expires then
				zones[i] = nil
			elseif z.x then
				local safe_r = z.radius + 50
				local d = H.dist2d_xy(z.x, z.y, x, y)
				local start = H.dist2d_xy(z.x, z.y, mx, my)
				local outward = start <= safe_r and d > start and (x-mx)*(mx-z.x) + (y-my)*(my-z.y) >= 0
				if (blink and d <= safe_r) or (not blink and not outward and H.point_to_seg_dist(z.x, z.y, mx, my, x, y) <= safe_r) then
					H.trace("zone", z.kind, "SKIP", blink and "landing" or "path", now)
					return true
				end
			end
		end
		if not next(zones) then state.util.zones = nil end
		return false
	end
end

function H.avoid_return(me, target)
	return target and Entity.IsEntity(target) and NPC.HasModifier(target, "modifier_item_blade_mail_reflect")
		and not (H.is_debuff_immune(me) or NPC.HasModifier(me, "modifier_black_king_bar_immune"))
end

local function cast_confirmed(ab, rec, now)
	if now <= rec.at or not rec.ready then return false end
	if Ability.GetCooldown and (Ability.GetCooldown(ab) or 0) > 0 then return true end
	return rec.charges and rec.charges > 0 and H.get_item_charges(ab) < rec.charges
end

local function external_cast_busy(me, rec, now)
	local busy
	for ab, cast in pairs(rec.casts) do
		local live = Entity.IsAbility(ab)
		local phase = live and now < cast.until_at + 1.0 and (H.is_ab_in_phase(ab) or (Ability.IsChannelling and Ability.IsChannelling(ab)))
		local done = now < cast.until_at and not phase and live and state.frame_in_update and state.orders.combo_priority
			and cast_confirmed(ab, cast, now) and not H.is_self_channelling(me)
		if now >= cast.at and (phase or (now < cast.until_at and not done)) then
			busy = cast.tag
		else
			rec.casts[ab] = nil
		end
	end
	if not busy then rec.casts = nil end
	return busy
end

function H.foreign_busy(me, now)
	local ord = state.orders
	local rec = ord.external
	if rec then
		if rec.hero == me and now >= rec.at then
			local cast = rec.casts and external_cast_busy(me, rec, now)
			if cast then return true, cast end
			if now < rec.until_at then return true, rec.tag end
		end
		ord.external = nil
	end
	local move = ord.passive
	if move then
		if move.hero ~= me or now < move.at or now >= move.until_at then
			ord.passive = nil
		elseif not state.frame_in_update or not ord.combo_priority or now - move.at < 0.03 then
			return true, "unknown_move"
		end
	end
	return false
end

local function protect_external(me, data, now, tag, name, delay, cast, motion)
	local ord, issuer = state.orders, data.orderIssuer
	local pi = Enum.PlayerOrderIssuer
	if motion and data.identifier == "unknown" and data.npc == me and (issuer == nil
		or issuer == pi.DOTA_ORDER_ISSUER_SELECTED_UNITS or issuer == pi.DOTA_ORDER_ISSUER_CURRENT_UNIT_ONLY
		or issuer == pi.DOTA_ORDER_ISSUER_HERO_ONLY) then
		local move = ord.passive
		if not move or move.hero ~= me or now < move.at or now >= move.until_at then
			move = { hero = me, at = now, until_at = now }
			ord.passive = move
		end
		move.until_at = math.max(move.until_at, now + delay)
		return true
	end
	local rec = ord.external
	if not rec or rec.hero ~= me or now < rec.at then
		rec = { hero = me, at = now, until_at = now }
		ord.external = rec
	end
	if cast and name then
		local ab = data.ability
		local fast = name == K.AB_Q or name == K.AB_E or name == K.AB_R
			or name == "item_abyssal_blade"
			or name == "item_sheepstick" or name == "item_orchid" or name == "item_bloodthorn"
			or name == "item_urn_of_shadows" or name == "item_spirit_vessel" or name == "item_essence_distiller"
			or name == "item_shivas_guard" or name == "item_veil_of_discord" or name == "item_rod_of_atos"
		local ready = fast and not tag:lower():find("dodg", 1, true) and Ability.GetCooldown and Ability.GetCooldown(ab) == 0
		if not ready and rec.until_at < now + delay then
			rec.tag, rec.until_at = tag, now + delay
		end
		rec.casts = rec.casts or {}
		local prev = rec.casts[ab]
		rec.casts[ab] = { at = now, tag = tag, ready = ready, until_at = math.max(now + delay, prev and prev.until_at or now),
			charges = ready and name:sub(1,5) == "item_" and H.get_item_charges(ab) or nil }
	elseif rec.until_at < now + delay then
		rec.tag, rec.until_at = tag, now + delay
	end
end

local function observe_d_cast(me, o, ab, pos, target, now)
	local u = Enum and Enum.UnitOrder
	if not u or not ab then return false end
	local ground_cast = o == u.DOTA_UNIT_ORDER_CAST_POSITION and pos and pos.x and pos.y
	local self_cast = o == u.DOTA_UNIT_ORDER_CAST_TARGET and target == me
	if not ground_cast and not self_cast then return false end
	if ab ~= H.ensure_es_abilities(me).d or H.is_silenced(me) or H.is_stunned_or_hexed(me)
		or not H.is_ability_ready(ab, 0) or (Ability.GetCooldown and (Ability.GetCooldown(ab) or 0) > 0)
		or H.get_stone_charges(me) <= 0 then
		return false
	end
	if ground_cast then
		local mx, my = H.get_xyz(me)
		if mx and H.dist2d_xy(mx, my, pos.x, pos.y) <= H.get_d_range(me, ab) + 5 then
			local prev = state.stones.pending
			if not prev or prev.at ~= now or prev.x ~= pos.x or prev.y ~= pos.y then
				if H.note_mag_stone then H.note_mag_stone(me, pos.x, pos.y, now) end
				local ttl = math.max(K.STONE_PENDING_TTL, H.get_ping() + 0.12)
				state.stones.pending = { x = pos.x, y = pos.y, at = now, expire_at = now + ttl }
				state.stones.lock_until = math.max(state.stones.lock_until or 0, now + K.STONE_LOCK_SEC)
			end
		end
	end
	return true
end

local function note_control(me, name, target, now, own)
	if (name ~= "item_abyssal_blade" and name ~= "item_sheepstick") or not target or not Entity.IsEntity(target)
		or H.is_linkens_protected(target) then return end
	local ord = state.orders
	ord.controls = ord.controls or {}
	local hold_roll = own or name == "item_abyssal_blade"
	if not hold_roll then
		local x, y = H.get_xyz(me)
		local tx, ty = H.get_xyz(target)
		hold_roll = x and tx and H.dist2d_xy(x, y, tx, ty) <= 420
	end
	ord.controls[target] = { at = now, until_at = now + H.get_ping() + 0.16, hold_roll = hold_roll }
end

function H.pending_control(target, now, roll)
	local slots = state.orders.controls
	local rec = slots and slots[target]
	if not rec then return false end
	if now < rec.at or now >= rec.until_at then slots[target] = nil return false end
	return not roll or rec.hold_roll
end

function H.observe_external(me, data, now)
	local u, order = Enum.UnitOrder, data.order
	local ab = data.ability
	local actor = data.npc
	if actor == nil and ab and Entity.IsAbility(ab) and Ability.GetOwner then actor = Ability.GetOwner(ab) end
	if actor ~= me then return end
	local cast = order == u.DOTA_UNIT_ORDER_CAST_POSITION or order == u.DOTA_UNIT_ORDER_CAST_TARGET or order == u.DOTA_UNIT_ORDER_CAST_NO_TARGET
		or (u.DOTA_UNIT_ORDER_CAST_TARGET_TREE and order == u.DOTA_UNIT_ORDER_CAST_TARGET_TREE)
	local move = order == u.DOTA_UNIT_ORDER_MOVE_TO_POSITION or (u.DOTA_UNIT_ORDER_MOVE_TO_TARGET and order == u.DOTA_UNIT_ORDER_MOVE_TO_TARGET)
	local hold = order == u.DOTA_UNIT_ORDER_STOP or order == u.DOTA_UNIT_ORDER_HOLD_POSITION
	local attack = order == u.DOTA_UNIT_ORDER_ATTACK_TARGET or (u.DOTA_UNIT_ORDER_ATTACK_MOVE and order == u.DOTA_UNIT_ORDER_ATTACK_MOVE)
	if not cast and not move and not hold and not attack then return end
	local tag = type(data.identifier) == "string" and data.identifier:sub(1,48):gsub("[^%w_.%-]", "_") or ""
	if tag == "" then tag = "unknown" end
	local name = cast and ab and Entity.IsAbility(ab) and Ability.GetName(ab)
	if name == "item_power_treads" then return end
	if name == "item_hurricane_pike" or name == "item_force_staff" then
		state.escape.force_until = now + 0.5 + H.get_ping()
		if data.target == me then state.escape.next_order_at = math.max(state.escape.next_order_at, state.escape.force_until) end
	elseif name == "item_glimmer_cape" and data.target == me then
		state.escape.cloak = now + 0.5 + H.get_ping()
	elseif name == "item_cyclone" or name == "item_wind_waker" then
		state.escape.cyclone_until = now + 0.4 + H.get_ping()
	end
	if state.active_mode == "ESCAPE" then
		state.escape.turn, state.escape.after = nil, nil
		if move or hold or attack then state.escape.lift, state.escape.wind_source = nil, nil end
	end
	local cp = name and Ability.GetCastPoint and Ability.GetCastPoint(ab, true) or 0
	local delay = cast and H.clamp(cp + H.get_ping() + 0.12, 0.15, 1.6) or (attack and 0.15 or 0.20)
	local ord = state.orders
	ord.last_attack = nil
	local passive = protect_external(me, data, now, tag, name, delay, cast, move or attack)
	if name then
		if name:sub(1,5) == "item_" then
			if name == "item_urn_of_shadows" or name == "item_spirit_vessel" or name == "item_essence_distiller" then
				ord.urn_until = now + 0.16 + H.get_ping()
			end
			ord.item_sent = ord.item_sent or {}
			ord.item_sent[ab] = { at = now, actor = me, attempt = -1 }
			note_control(me, name, data.target, now, false)
		else
			local observed = ord.observed or {}
			ord.observed = observed
			observed[ab] = { at = now, expires = now + delay + 0.16 }
		end
		if name == K.AB_D then
			observe_d_cast(me, order, ab, data.position, data.target, now)
		end
	end
	if state.roll.watching and not state.roll.moving and (move or hold)
		and not (passive and state.roll.combo_roll and ord.combo_priority and ui.combo_key:IsDown()) then
		state.roll.watching, state.roll.need_rock, state.roll.review = false, false, nil
	end
	if cfg.debug_trace and (not ord.ext_logged or now < ord.ext_logged or now - ord.ext_logged >= 0.35 or cast) then
		ord.ext_logged = now
		H.trace("external", name or (move and "move" or attack and "attack" or "stop"), "OBS", tag, now)
	end
end

function H.get_ping()
	if NetChannel and type(NetChannel.GetAvgLatency) == "function" then
		local flow = (Enum and Enum.Flow and Enum.Flow.FLOW_OUTGOING) or 0
		local p = NetChannel.GetAvgLatency(flow)
		if type(p) == "number" and p >= 0 then
			return H.clamp(p, 0.0, 0.35)
		end
	end
	return 0.03
end

function H.issue_order(me, order_type, target, pos, ability, queue, execute_fast)
	if not me or not Player or type(Player.PrepareUnitOrders) ~= "function" then
		return false
	end
	if not Players or type(Players.GetLocal) ~= "function" then
		return false
	end
	local pl = Players.GetLocal()
	if not pl then
		return false
	end
	if (state.orders.external or state.orders.passive) and (state.frame_in_update or order_type == Enum.UnitOrder.DOTA_UNIT_ORDER_STOP)
		and H.foreign_busy(me, state.frame_in_update and state.frame_now or GameRules.GetGameTime()) then return false end
	if state.util.zones and order_type == Enum.UnitOrder.DOTA_UNIT_ORDER_ATTACK_TARGET and target then
		local x,y = H.get_xyz(target)
		local mx,my = H.get_xyz(me)
		if mx and x and H.dist2d_xy(mx,my,x,y) > (NPC.GetAttackRange(me) or 150)
			and H.entry_blocked(me,x,y,false,state.frame_now) then return false end
	end
	if pos and state.util.zones then
		local now = state.frame_in_update and state.frame_now or GameRules.GetGameTime()
		if order_type == Enum.UnitOrder.DOTA_UNIT_ORDER_MOVE_TO_POSITION then
			if H.entry_blocked(me, pos.x, pos.y, false, now) then return false end
		elseif order_type == Enum.UnitOrder.DOTA_UNIT_ORDER_CAST_POSITION and ability and Entity.IsAbility(ability) then
			local name = Ability.GetName(ability)
			if name == K.AB_W then
				local mx, my = H.get_xyz(me)
				if not mx then return false end
				local dx, dy = H.unit_dir(pos.x - mx, pos.y - my)
				local spec = H.get_w_spec(me, ability)
				local rock = H.get_stone_charges(me) > 0 or H.find_stone_on_segment(mx, my, mx+dx*spec.dist, my+dy*spec.dist, spec.radius, true, now)
				local reach = rock and spec.rock_dist or spec.dist
				if H.entry_blocked(me, mx+dx*reach, my+dy*reach, false, now) then return false end
			else
				for i=1,#K.BLINK_NAMES do
					if name == K.BLINK_NAMES[i] and H.entry_blocked(me, pos.x, pos.y, true, now) then return false end
				end
			end
		end
	end
	local vpos = pos or Vector(0, 0, 0)
	local issuer = Enum.PlayerOrderIssuer.DOTA_ORDER_ISSUER_PASSED_UNIT_ONLY
	local ord = state.orders
	local watch = ability and state.frame_in_update and (state.active_mode == "COMBO" or state.active_mode == "TRADE")
		and Entity.IsAbility(ability) and Ability.GetCooldown and Ability.GetCooldown(ability) == 0
	local charges = watch and (Ability.GetName(ability) or ""):sub(1,5) == "item_" and H.get_item_charges(ability) or nil
	ord.internal = true
	local sent = Player.PrepareUnitOrders(pl, order_type, target, vpos, ability, issuer, me, queue == true, false, false, execute_fast ~= false, K.ORDER_TAG)
	ord.internal = false
	if sent == false then
		if cfg.debug_trace then H.trace("order", ability and Ability.GetName(ability) or tostring(order_type), "SKIP", "refused", GameRules.GetGameTime()) end
		return false
	end
	ord.serial = (ord.serial or 0) + 1
	ord.last_ready, ord.last_charges = watch and ability or nil, charges
	ord.last_instant = charges and order_type == Enum.UnitOrder.DOTA_UNIT_ORDER_CAST_NO_TARGET
		and (not Ability.GetCastPoint or (Ability.GetCastPoint(ability, true) or 0) <= 0)
	if ord.start and not ord.start.order then
		ord.start.order = ability and Ability.GetName(ability) or tostring(order_type)
	end
	if ord.start and ability and not ord.start.spell then
		local name = Ability.GetName(ability)
		if name and name:sub(1,13) == "earth_spirit_" then ord.start.spell = name end
	end
	if ability or order_type == Enum.UnitOrder.DOTA_UNIT_ORDER_STOP then
		local now = state.frame_in_update and state.frame_now or GameRules.GetGameTime()
		if ability and state.frame_in_update and Entity.IsAbility(ability) then
			local name = Ability.GetName(ability)
			if name and name:sub(1, 5) == "item_" then
				local sent_items = ord.item_sent or {}
				ord.item_sent = sent_items
				sent_items[ability] = { at = now, actor = me, attempt = state.hud.seq }
				note_control(me, name, target, now, true)
			end
		end
		if ability and H.hud_order then
			H.hud_order(me, ability, target, pos, now)
		elseif not ability and H.hud_hint then
			H.hud_hint("STOP", "sent", nil, now)
		end
	end
	return true
end

function H.order_cast_pos(me, ab, x, y, z, queue)
	if not ab or x == nil or y == nil then
		return false
	end
	return H.issue_order(me, Enum.UnitOrder.DOTA_UNIT_ORDER_CAST_POSITION, nil, Vector(x, y, z or 0), ab, queue == true, true)
end

function H.order_cast_target(me, ab, target, queue)
	if not ab or not target then
		return false
	end
	return H.issue_order(me, Enum.UnitOrder.DOTA_UNIT_ORDER_CAST_TARGET, target, nil, ab, queue == true, true)
end

function H.order_cast_no_target(me, ab, now, queue)
	if not ab then
		return false
	end
	local ts = tonumber(now) or 0
	local ord = state.orders
	if ord.last_notarget_ab == ab and ts >= ord.last_notarget_at and (ts - ord.last_notarget_at) < K.CAST_NO_TARGET_MIN_GAP then
		return false
	end
	local ok = H.issue_order(me, Enum.UnitOrder.DOTA_UNIT_ORDER_CAST_NO_TARGET, nil, nil, ab, queue == true, true)
	if ok then
		ord.last_notarget_ab = ab
		ord.last_notarget_at = ts
	end
	return ok
end

function H.order_stop(me)
	return H.issue_order(me, Enum.UnitOrder.DOTA_UNIT_ORDER_STOP, nil, nil, nil, false, true)
end

function H.is_ability_ready(ab, mana)
	if not ab or not Entity or not Entity.IsAbility(ab) then
		return false
	end
	if not Ability or type(Ability.GetLevel) ~= "function" then
		return false
	end
	if state.frame_in_update and state.orders.observed then
		local rec = state.orders.observed[ab]
		if rec then
			if state.frame_now >= rec.at and state.frame_now < rec.expires then return false end
			state.orders.observed[ab] = nil
		end
	end
	if state.frame_in_update and (ab == state.ab.q or ab == state.ab.e or ab == state.ab.r or ab == state.ab.w or ab == state.ab.f)
		and Ability.GetCooldown and (Ability.GetCooldown(ab) or 0) > 0 then return false end
	if Ability.GetLevel(ab) <= 0 then
		return false
	end
	if type(Ability.CanBeExecuted) == "function" and Ability.CanBeExecuted(ab) ~= -1 then
		return false
	end
	if type(Ability.IsCastable) == "function" and not Ability.IsCastable(ab, mana or 0) then
		return false
	end
	return true
end

function H.ab_val(ab, key, fallback)
	if not ab or not Ability or type(Ability.GetLevelSpecialValueFor) ~= "function" then
		return fallback
	end
	local v = Ability.GetLevelSpecialValueFor(ab, key, -1)
	if type(v) ~= "number" or v <= 0 then
		return fallback
	end
	return v
end

function H.get_cast_bonus(me)
	if not me or not NPC or type(NPC.GetCastRangeBonus) ~= "function" then
		return 0
	end
	local b = NPC.GetCastRangeBonus(me)
	if type(b) ~= "number" or b < 0 then
		return 0
	end
	return b
end

function H.get_hull(npc)
	if not npc or not NPC or type(NPC.GetHullRadius) ~= "function" then
		return 24
	end
	local h = NPC.GetHullRadius(npc)
	if type(h) ~= "number" or h <= 0 then
		return 24
	end
	return H.clamp(h, 8, 48)
end

function H.get_q_spec(me, q)
	local bonus = H.get_cast_bonus(me)
	local base_cr = (q and Ability and type(Ability.GetCastRange) == "function") and Ability.GetCastRange(q) or 150
	if type(base_cr) ~= "number" or base_cr <= 0 then
		base_cr = 150
	end
	return {
		cast_range = base_cr + bonus,
		search_aoe = H.ab_val(q, "rock_search_aoe", K.Q_DEFAULT_SEARCH_AOE),
		radius = H.ab_val(q, "radius", K.Q_DEFAULT_RADIUS),
		speed = H.ab_val(q, "speed", K.Q_DEFAULT_SPEED),
		unit_dist = H.ab_val(q, "unit_distance", 600),
		rock_dist = H.ab_val(q, "rock_distance", K.Q_DEFAULT_ROCK_DIST),
	}
end

function H.get_w_spec(me, w)
	local dist = H.ab_val(w, "distance", K.ROLL_DEFAULT_DIST)
	local mult = H.ab_val(w, "rock_distance_multiplier", K.ROLL_DEFAULT_ROCK_MULT)
	local stun_base = H.ab_val(w, "stun_duration", 0.5)
	local stun_bonus = H.ab_val(w, "rock_bonus_duration", 0.5)
	return {
		delay = H.ab_val(w, "delay", K.ROLL_DEFAULT_DELAY),
		radius = H.ab_val(w, "radius", K.ROLL_DEFAULT_RADIUS),
		speed = H.ab_val(w, "speed", K.ROLL_DEFAULT_SPEED),
		rock_speed = H.ab_val(w, "rock_speed", K.ROLL_DEFAULT_ROCK_SPEED),
		dist = dist,
		rock_dist = dist * mult,
		stun_base = stun_base,
		stun_rock = stun_base + stun_bonus,
	}
end

function H.get_e_spec(me, e)
	local bonus = H.get_cast_bonus(me)
	local level = math.max(1, math.min(4, e and Ability.GetLevel and Ability.GetLevel(e) or 1))
	local base_cr = e and Ability.GetCastRange and Ability.GetCastRange(e)
	if type(base_cr) ~= "number" or base_cr <= 0 then base_cr = 1000 + (level - 1) * 100 end
	local has_shard = H.has_shard(me)
	local ally_raw = H.ab_val(e, "cast_range_heroes", 550 + (level - 1) * 50)
	local ally_speed = H.ab_val(e, "pull_units_per_second_heroes", 600)
	if has_shard then
		if ally_raw < 760 then
			ally_raw = ally_raw * 1.5
		end
		if ally_speed < 760 then
			ally_speed = ally_speed * 1.5
		end
	end
	local cp = (e and Ability and type(Ability.GetCastPoint) == "function") and Ability.GetCastPoint(e, true) or K.E_DEFAULT_CP
	if type(cp) ~= "number" or cp < 0 then
		cp = K.E_DEFAULT_CP
	end
	return {
		stone_range = base_cr + bonus,
		ally_range = ally_raw + bonus,
		pull_speed = H.ab_val(e, "pull_units_per_second", K.E_DEFAULT_SPEED),
		ally_speed = ally_speed,
		radius = H.ab_val(e, "radius", K.E_DEFAULT_RADIUS),
		cast_point = cp,
	}
end

function H.get_d_range(me, d)
	local base_cr = (d and Ability and type(Ability.GetCastRange) == "function") and Ability.GetCastRange(d) or 1100
	if type(base_cr) ~= "number" or base_cr <= 0 then
		base_cr = 1100
	end
	return base_cr + H.get_cast_bonus(me)
end

function H.unit_dir(dx, dy)
	local len = math.sqrt(dx * dx + dy * dy)
	if len < 0.001 then
		return 0, 0, 0
	end
	return dx / len, dy / len, len
end

function H.point_to_seg_dist(px, py, ax, ay, bx, by)
	local abx = bx - ax
	local aby = by - ay
	local ab2 = abx * abx + aby * aby
	if ab2 < 0.0001 then
		return H.dist2d_xy(px, py, ax, ay), 0, ax, ay
	end
	local t = ((px - ax) * abx + (py - ay) * aby) / ab2
	t = H.clamp(t, 0, 1)
	local cx = ax + abx * t
	local cy = ay + aby * t
	return H.dist2d_xy(px, py, cx, cy), t, cx, cy
end

function H.ensure_es_abilities(me)
	local ab = state.ab
	if not me then
		return ab
	end
	if ab.owner ~= me or not ab.q or not ab.w or not ab.e or not ab.d then
		H.get_es_abilities(me)
	end
	return ab
end

function H.is_kickable_unit(u, me)
	if not u or u == me or not Entity or not Entity.IsEntity(u) or not Entity.IsAlive(u) then
		return false
	end
	if NPC and type(NPC.IsStructure) == "function" and NPC.IsStructure(u) then
		return false
	end
	if NPC and type(NPC.IsCourier) == "function" and NPC.IsCourier(u) then
		return false
	end
	if Entity.IsHero(u) then
		return true
	end
	if NPC and type(NPC.GetUnitName) == "function" then
		local nm = NPC.GetUnitName(u)
		if nm == K.STONE_UNIT or (type(nm) == "string" and nm:find("ward", 1, true)) then
			return false
		end
	end
	if NPC and type(NPC.IsCreep) == "function" and NPC.IsCreep(u) then
		return true
	end
	return false
end

function H.has_closer_kickable_or_stone(me, target, dist, now)
	local mx, my, mz = H.get_xyz(me)
	if not mx then
		return false
	end
	if H.find_stone_near(mx, my, math.max(10, dist - 5), true, now) ~= nil then
		return true
	end
	if NPCs and type(NPCs.InRadius) == "function" then
		local my_team = Entity.GetTeamNum(me)
		local nearby = NPCs.InRadius(Vector(mx, my, mz), math.max(10, dist), my_team, Enum.TeamType.TEAM_BOTH, false, true)
		if type(nearby) == "table" then
			for i = 1, #nearby do
				local u = nearby[i]
				if u ~= target and H.is_kickable_unit(u, me) then
					local ux, uy = H.get_xyz(u)
					if ux and H.dist2d_xy(mx, my, ux, uy) < (dist - 5) then
						return true
					end
				end
			end
		end
	end
	return false
end

function H.track_combo_wait(now, lock, next_at, trade)
	local ord, c = state.orders, state.combo
	if lock then c.cast_lock_until = lock end
	if next_at then c.next_order_at = next_at end
	local ab = ord.last_ready
	if not state.frame_in_update or not ab then return end
	local item = ord.last_charges ~= nil
	if not item and ab ~= state.ab.q and ab ~= state.ab.e and ab ~= state.ab.r then return end
	ord.wait = { ab = ab, at = now, serial = ord.serial, ready = true, charges = ord.last_charges,
		lock = lock, next_at = next_at, trade = trade, trade_at = trade and trade.next_at,
		until_at = math.max(lock or 0, next_at or 0, trade and trade.next_at or 0) }
end

function H.advance_combo_wait(me, now)
	local ord, c = state.orders, state.combo
	local w = ord.wait
	if not w then return false end
	if w.serial ~= ord.serial or now < w.at or now > w.until_at + 0.6 or not Entity.IsAbility(w.ab) then
		ord.wait = nil
		return false
	end
	if H.is_ab_in_phase(w.ab) or (Ability.IsChannelling and Ability.IsChannelling(w.ab)) then return true end
	if now >= w.until_at then ord.wait = nil return false end
	if not cast_confirmed(w.ab, w, now) or H.is_self_channelling(me) then return false end
	if w.lock and c.cast_lock_until == w.lock then c.cast_lock_until = 0 end
	if w.next_at and c.next_order_at == w.next_at then c.next_order_at = 0 end
	if w.trade and w.trade == state.trade and w.trade.next_at == w.trade_at then w.trade.next_at = now end
	ord.wait = nil
	if cfg.debug_trace then H.trace("combo_ack", Ability.GetName(w.ab), "OBS", "confirmed", now,
		string.format(" elapsed_ms=%.0f", (now-w.at)*1000)) end
	return false
end

function H.max_cast_lock_until()
	return math.max(
		state.combo.cast_lock_until or 0,
		state.insec.cast_lock_until or 0,
		state.save.cast_lock_until or 0,
		state.escape.cast_lock_until or 0,
		state.util.cast_lock_until or 0
	)
end

function H.refresh_stones(me, now)
	local st = state.stones
	local ts = tonumber(now) or 0
	st.scan_at = ts
	local mx, my, mz = H.get_xyz(me)
	if not mx then
		for i = 1, st.n do
			if st.list[i] then st.list[i].ent = nil end
		end
		st.n = 0
		return 0
	end
	local my_team = Entity.GetTeamNum(me)
	local raw_units = nil
	if NPCs and type(NPCs.InRadius) == "function" then
		raw_units = NPCs.InRadius(Vector(mx, my, mz), 2000, my_team, Enum.TeamType.TEAM_BOTH, false, false)
	elseif NPCs and type(NPCs.GetAll) == "function" then
		raw_units = NPCs.GetAll()
	end
	local n = 0
	local list = st.list
	if type(raw_units) == "table" then
		for i = 1, #raw_units do
			local u = raw_units[i]
			if u and Entity.IsEntity(u) and Entity.IsAlive(u) and NPC.GetUnitName(u) == K.STONE_UNIT then
				local sx, sy, sz = H.get_xyz(u)
				if sx then
					n = n + 1
					local slot = list[n]
					if slot then
						slot.ent = u
						slot.x = sx
						slot.y = sy
						slot.z = sz or 0
					else
						list[n] = { ent = u, x = sx, y = sy, z = sz or 0 }
					end
				end
				local c = state.combo.chain
				if c and sx and not c.ent and ts >= c.at and ts <= c.resolve_until and H.dist2d_xy(sx, sy, c.x, c.y) <= c.reach + (ts - c.at) * c.speed then
					local dd = H.dist2d_xy(sx, sy, c.x, c.y)
					local along = (sx-c.x)*c.dx + (sy-c.y)*c.dy
					if not c.exclude[u] and math.abs((sx-c.x)*c.dy - (sy-c.y)*c.dx) <= c.reach and along >= -c.reach and (not c.match_d or dd < c.match_d) then
						c.match_d, c.match = dd, u
					end
				end
			end
		end
	end
	for i = n + 1, #list do
		if list[i] then
			list[i].ent = nil
		end
	end
	st.n = n
	local c = state.combo.chain
	if c then
		if not c.ent and c.match then c.ent = c.match end
		if ts < c.at or ts > c.end_at or (not c.ent and ts > c.resolve_until)
			or (c.ent and (not Entity.IsEntity(c.ent) or not Entity.IsAlive(c.ent))) then state.combo.chain = nil end
	end
	local pend = st.pending
	if pend then
		if ts >= pend.expire_at or ts < pend.at then
			st.pending = nil
		else
			for i = 1, n do
				local s = list[i]
				if H.dist2d_xy(s.x, s.y, pend.x, pend.y) <= 90 then
					st.pending = nil
					break
				end
			end
		end
	end
	return n
end

function H.find_stone_near(x, y, radius, include_pending, now)
	local st = state.stones
	local best_d = radius + 0.001
	local bx, by, bent, bpend = nil, nil, nil, false
	local list = st.list
	for i = 1, st.n do
		local s = list[i]
		local d = H.dist2d_xy(x, y, s.x, s.y)
		if d < best_d then
			best_d = d
			bx, by, bent, bpend = s.x, s.y, s.ent, false
		end
	end
	if include_pending and st.pending then
		local ts = tonumber(now) or 0
		if ts >= st.pending.at and ts < st.pending.expire_at then
			local d = H.dist2d_xy(x, y, st.pending.x, st.pending.y)
			if d < best_d then
				best_d = d
				bx, by, bent, bpend = st.pending.x, st.pending.y, nil, true
			end
		end
	end
	if not bx then
		return nil
	end
	return bx, by, best_d, bpend, bent
end

function H.find_stone_on_segment(ax, ay, bx, by, width, include_pending, now)
	local st = state.stones
	local udx, udy, seg_len = H.unit_dir(bx - ax, by - ay)
	if seg_len < 0.001 then
		return nil
	end
	local best_t = 2.0
	local best_perp = 999999
	local sx, sy, sent, spend = nil, nil, nil, false
	local list = st.list
	for i = 1, st.n do
		local s = list[i]
		local proj = (s.x - ax) * udx + (s.y - ay) * udy
		if proj >= -30 and proj <= (seg_len + 30) then
			local perp, t = H.point_to_seg_dist(s.x, s.y, ax, ay, bx, by)
			if perp <= width and (t < best_t or (t == best_t and perp < best_perp)) then
				best_t = t
				best_perp = perp
				sx, sy, sent, spend = s.x, s.y, s.ent, false
			end
		end
	end
	if include_pending and st.pending then
		local ts = tonumber(now) or 0
		if ts >= st.pending.at and ts < st.pending.expire_at then
			local px, py = st.pending.x, st.pending.y
			local proj = (px - ax) * udx + (py - ay) * udy
			if proj >= -30 and proj <= (seg_len + 30) then
				local perp, t = H.point_to_seg_dist(px, py, ax, ay, bx, by)
				if perp <= width and (t < best_t or (t == best_t and perp < best_perp)) then
					best_t = t
					best_perp = perp
					sx, sy, sent, spend = px, py, nil, true
				end
			end
		end
	end
	if not sx then
		return nil
	end
	return sx, sy, best_t, best_perp, spend, sent
end

function H.can_place_stone(me, x, y, now, reserve_override)
	if not me or x == nil or y == nil then
		return false
	end
	local ts = tonumber(now) or 0
	local st = state.stones
	if ts < st.lock_until and (st.lock_until - ts) < 1.0 then
		return false
	end
	local reserve = reserve_override
	if reserve == nil then
		reserve = cfg.stone_reserve or 1
	end
	local charges = H.get_stone_charges(me)
	if charges <= reserve then
		return false
	end
	local d = state.ab.d
	if not d or not H.is_ability_ready(d, 0) then
		return false
	end
	local mx, my = H.get_xyz(me)
	if not mx then
		return false
	end
	local dr = H.get_d_range(me, d)
	if H.dist2d_xy(mx, my, x, y) > (dr - 5) then
		return false
	end
	return true
end

function H.place_stone(me, x, y, z, now, reserve_override, queue)
	if not H.can_place_stone(me, x, y, now, reserve_override) then
		return false
	end
	local d = state.ab.d
	local ok = H.order_cast_pos(me, d, x, y, z or 0, queue == true)
	if not ok then
		return false
	end
	local ts = tonumber(now) or 0
	state.stones.lock_until = ts + K.STONE_LOCK_SEC
	state.stones.pending = {
		x = x,
		y = y,
		at = ts,
		expire_at = ts + K.STONE_PENDING_TTL,
	}
	if H.note_mag_stone then H.note_mag_stone(me, x, y, ts) end
	H.trace("stone", "ground", "CAST", "place", ts)
	return true
end

function H.get_unit_cc_rem(npc, now)
	local cache
	if npc and state.frame_in_update and state.frame_now == now then
		if state.cc_at ~= now or not state.cc_cache then
			state.cc_cache, state.cc_at = {}, now
		end
		cache = state.cc_cache
		if cache[npc] then return cache[npc] end
	end
	local out = {
		hard_cc_rem = 0,
		root_rem = 0,
		invuln_rem = 0,
		bkb_rem = 0,
		silence_rem = 0,
		is_immobile = false,
		is_invuln = false,
		is_bkb = false,
	}
	if not npc or not Entity or not Entity.IsEntity(npc) then
		return out
	end
	local ts = tonumber(now) or 0
	local ms = Enum and Enum.ModifierState
	local state_invuln = false
	local state_bkb = false
	local state_stun_or_hex, stunned, hexed = false, false, false
	local has_manta_phase = false
	local has_other_invuln = false
	if ms and NPC and type(NPC.HasState) == "function" then
		if ms.MODIFIER_STATE_STUNNED ~= nil and NPC.HasState(npc, ms.MODIFIER_STATE_STUNNED) then
			out.is_immobile = true
			state_stun_or_hex, stunned = true, true
		end
		if ms.MODIFIER_STATE_HEXED ~= nil and NPC.HasState(npc, ms.MODIFIER_STATE_HEXED) then
			out.is_immobile = true
			state_stun_or_hex, hexed = true, true
		end
		if ms.MODIFIER_STATE_ROOTED ~= nil and NPC.HasState(npc, ms.MODIFIER_STATE_ROOTED) then
			out.is_immobile = true
		end
		if ms.MODIFIER_STATE_TETHERED ~= nil and NPC.HasState(npc, ms.MODIFIER_STATE_TETHERED) then
			out.is_immobile = true
		end
		if ms.MODIFIER_STATE_INVULNERABLE ~= nil and NPC.HasState(npc, ms.MODIFIER_STATE_INVULNERABLE) then
			state_invuln = true
		end
		if ms.MODIFIER_STATE_OUT_OF_GAME ~= nil and NPC.HasState(npc, ms.MODIFIER_STATE_OUT_OF_GAME) then
			state_invuln = true
		end
		if ms.MODIFIER_STATE_DEBUFF_IMMUNE ~= nil and NPC.HasState(npc, ms.MODIFIER_STATE_DEBUFF_IMMUNE) then
			state_bkb = true
		end
	end
	if NPC and type(NPC.GetModifiers) == "function" and Modifier and type(Modifier.GetName) == "function" then
		local mods = NPC.GetModifiers(npc)
		if type(mods) == "table" then
			for i = 1, #mods do
				local mod = mods[i]
				if mod then
					local name = Modifier.GetName(mod) or ""
					local die = (type(Modifier.GetDieTime) == "function") and Modifier.GetDieTime(mod) or 0
					local timed = (type(die) == "number" and die > 0)
					if not timed or die > ts then
						local rem = timed and (die - ts) or 0
						if K.SAVE_AREA[name] then
							if not out.area then out.area = mod
							else
								out.extra_fields = out.extra_fields or {}
								out.extra_fields[#out.extra_fields+1] = mod
							end
						end
						local hex = name == "modifier_lion_voodoo" or name == "modifier_shadow_shaman_voodoo" or name == "modifier_sheepstick_debuff"
						local stun = not hex and (name == "modifier_stunned" or K.SAVE_CONTROL[name])
						if not hex and not stun and state_stun_or_hex and timed and Modifier.GetState
							and (not Modifier.IsDebuff or Modifier.IsDebuff(mod)) then
							local mask = Modifier.GetState(mod)
							if type(mask) == "number" and math.tointeger(mask) then
								hex = hexed and ((mask >> ms.MODIFIER_STATE_HEXED) & 1) == 1
								stun = stunned and ((mask >> ms.MODIFIER_STATE_STUNNED) & 1) == 1
							end
						end
						if hex or stun then
							local active = (hex and hexed) or (stun and stunned)
								or (not state_stun_or_hex and (name == "modifier_stunned" or name == "modifier_sheepstick_debuff"))
							if not active or not timed then
								out.control_pending = not active and "control_state" or "control_duration"
								out.pending_id = name
							else
								if hex then out.hex_rem = math.max(out.hex_rem or 0, rem) end
								if stun then out.stun_rem = math.max(out.stun_rem or 0, rem) end
								if rem > (out.rescue_rem or 0) then out.rescue_rem, out.rescue_id = rem, name end
							end
						end
						if name == "modifier_manta_phase" then
							has_manta_phase = true
							out.is_invuln = true
							local mrem = timed and rem or 0.1
							if mrem > out.invuln_rem then out.invuln_rem = mrem end
						elseif K.STASIS_MODS[name] or (K.INVULN_MODS and K.INVULN_MODS[name]) then
							has_other_invuln = true
							out.is_invuln = true
							local irem = timed and rem or 99
							if irem > out.invuln_rem then out.invuln_rem = irem end
						end
						if name == "modifier_black_king_bar_immune" or name == "modifier_juggernaut_blade_fury" or name == "modifier_life_stealer_rage" or name == "modifier_omniknight_repel" or name == "modifier_item_minotaur_horn" then
							out.is_bkb = true
							if rem > out.bkb_rem then out.bkb_rem = rem end
						end
						if K.ROOT_LEASH_MODS[name] then
							out.is_immobile = true
							if rem > out.root_rem then out.root_rem = rem end
						end
						if name == "modifier_stunned"
							or name == "modifier_sheepstick_debuff"
							or name == "modifier_earth_spirit_rolling_boulder_stun"
							or name:find("voodoo", 1, true)
							or (name:find("shackle", 1, true) and (name ~= "modifier_shadow_shaman_shackles" or state_stun_or_hex))
							or (state_stun_or_hex and timed and name:find("stun", 1, true))
							or K.ALLY_PRIORITY_CC_MODS[name]
						then
							out.is_immobile = true
							if not timed then out.hard_unknown = true end
						if rem > out.hard_cc_rem then out.hard_cc_rem = rem end
						end
						if K.SILENCE_MODS and K.SILENCE_MODS[name] then
							if not timed then out.silence_unknown = true end
						if rem > out.silence_rem then out.silence_rem = rem end
						end
					end
				end
			end
		end
	end
	if state_stun_or_hex and out.hard_cc_rem <= 0 then out.hard_unknown = true end
	if out.silence_rem <= 0 and ms and ms.MODIFIER_STATE_SILENCED and NPC.HasState and NPC.HasState(npc, ms.MODIFIER_STATE_SILENCED) then
		out.silence_unknown = true
	end
	if out.hard_unknown then out.hard_cc_rem = math.max(0.50, out.hard_cc_rem) end
	if out.silence_unknown then out.silence_rem = math.max(0.50, out.silence_rem) end
	if state_invuln and (not has_manta_phase or has_other_invuln) then
		out.is_invuln = true
	end
	if state_bkb then
		out.is_bkb = true
	end
	if out.is_invuln and out.invuln_rem == 0 then
		out.invuln_rem = 99
	end
	if out.is_bkb and out.bkb_rem == 0 then
		out.bkb_rem = 99
	end
	if cache then cache[npc] = out end
	return out
end

function H.update_enemy_tracks(me, now)
	if not me then
		return
	end
	local ts = tonumber(now) or 0
	local my_team = Entity.GetTeamNum(me)
	local tracks = state.tracks
	local mx, my = H.get_xyz(me)
	if mx then
		local m = state.motion or {}
		local dt = ts - (m.at or ts)
		m.vx, m.vy = nil, nil
		if m.me == me and dt > 0 and dt <= 0.15 and H.dist2d_xy(mx, my, m.x, m.y) <= 740 * dt then
			m.vx, m.vy = (mx - m.x)/dt, (my - m.y)/dt
		end
		m.me, m.x, m.y, m.at = me, mx, my, ts
		state.motion = m
	end
	local heroes = H.heroes()
	for i = 1, #heroes do
		local e = heroes[i]
		if H.is_valid_enemy_hero(e, my_team) then
			local x, y = H.get_xyz(e)
			if x then
				local running = true
				if NPC and type(NPC.IsRunning) == "function" then
					running = (NPC.IsRunning(e) == true)
				end
				local tr = tracks[e]
				if not tr then
					tracks[e] = {
						x = x,
						y = y,
						vx = 0,
						vy = 0,
						spd = 0,
						dir_x = 0,
						dir_y = 0,
						straight_age = 0,
						last_t = ts,
						running = running,
					}
				else
					local dt = ts - tr.last_t
					local step_d = H.dist2d_xy(x, y, tr.x, tr.y)
					if dt <= 0 or dt > 0.6 or step_d > 300 then
						tr.x = x
						tr.y = y
						tr.vx = 0
						tr.vy = 0
						tr.spd = 0
						tr.dir_x = 0
						tr.dir_y = 0
						tr.straight_age = 0
						tr.last_t = ts
						tr.running = running
					else
						local rvx = (x - tr.x) / dt
						local rvy = (y - tr.y) / dt
						local rspd = step_d / dt
						if (not running) or rspd < 35 then
							tr.vx = 0
							tr.vy = 0
							tr.spd = 0
							tr.dir_x = 0
							tr.dir_y = 0
							tr.straight_age = 0
						else
							local udx, udy = rvx / rspd, rvy / rspd
							local dot = (tr.spd >= 35) and (udx * tr.dir_x + udy * tr.dir_y) or 0
							if tr.spd >= 35 and dot >= 0.788 then
								tr.straight_age = tr.straight_age + dt
							else
								tr.straight_age = 0
							end
							tr.vx = rvx
							tr.vy = rvy
							tr.spd = rspd
							tr.dir_x = udx
							tr.dir_y = udy
						end
						tr.x = x
						tr.y = y
						tr.last_t = ts
						tr.running = running
					end
				end
			end
		end
	end
	for ent, tr in pairs(tracks) do
		if (not Entity.IsEntity(ent)) or (not Entity.IsAlive(ent)) or ts < tr.last_t or (ts - tr.last_t) > 3.0 then
			tracks[ent] = nil
		end
	end
end

function H.predict_pos(target, dt_lead, now)
	local tx, ty = H.get_xyz(target)
	if not tx then
		return nil, nil, 0
	end
	local lead = math.max(0, tonumber(dt_lead) or 0)
	if lead <= 0 then
		return tx, ty, 1.0
	end
	local tr = state.tracks[target]
	if not tr or (not tr.running) or tr.spd < 35 then
		return tx, ty, 1.0
	end
	local cc = H.get_unit_cc_rem(target, now)
	local eff_dt = lead
	if cc.is_immobile then
		local imm_rem = math.max(cc.hard_cc_rem, cc.root_rem)
		if imm_rem <= 0 or imm_rem >= lead then
			return tx, ty, 1.0
		end
		eff_dt = math.max(0, lead - imm_rem)
	end
	local scale = 0.60
	if tr.straight_age >= 0.30 then
		scale = 1.0
	elseif tr.straight_age >= 0.15 then
		scale = 0.80
	end
	local travel_x = tr.vx * eff_dt * scale
	local travel_y = tr.vy * eff_dt * scale
	local travel = math.sqrt(travel_x * travel_x + travel_y * travel_y)
	local ms = (NPC and type(NPC.GetMoveSpeed) == "function") and NPC.GetMoveSpeed(target) or tr.spd
	if type(ms) == "number" and ms > 0 then
		local max_travel = ms * eff_dt * 1.08
		if travel > max_travel and travel > 0.001 then
			local ratio = max_travel / travel
			travel_x = travel_x * ratio
			travel_y = travel_y * ratio
		end
	end
	return tx + travel_x, ty + travel_y, scale
end

function H.roll_contact_time(w_spec, dist, speed, hit_pad, ramp)
	local travel = math.max(0, dist - hit_pad)
	local slow = math.min(travel, ramp or 0)
	return w_spec.delay + H.get_ping() + slow / w_spec.speed + (travel - slow) / speed
end

function H.roll_contact_end(spec, dist, speed, pad, ramp)
	local extent = speed == spec.rock_speed and spec.rock_dist or spec.dist
	local stop = math.min(extent, dist + pad, dist + speed * 0.03)
	return H.roll_contact_time(spec, stop, speed, 0, ramp)
end

function H.roll_stone_contact(mx, my, dx, dy, dist, spec, pad, now)
	local span = math.min(spec.dist, math.max(0, dist - pad))
	local width = math.max(80, spec.radius - 20)
	local first, ent, pending
	local st = state.stones
	for i = 1, st.n + 1 do
		local is_pending = i > st.n
		local s = is_pending and st.pending or st.list[i]
		if s and ((not is_pending and s.ent) or (is_pending and s.at and now >= s.at and now < s.expire_at)) then
			local a, b = s.x - mx, s.y - my
			local proj, cross = a * dx + b * dy, a * dy - b * dx
			if proj >= -30 and math.abs(cross) <= width then
				local contact = math.max(0, proj - math.sqrt(width * width - cross * cross))
				if contact <= span and (not first or contact < first) then
					first, ent, pending = contact, s.ent, is_pending
				end
			end
		end
	end
	return first, ent, pending
end

local function ray_entry(x, y, dx, dy, radius, length)
	local c = x*x + y*y - radius*radius
	if c <= 0 then return 0 end
	local b = x*dx + y*dy
	if b <= 0 then return end
	local a = dx*dx + dy*dy
	local disc = b*b - a*c
	if disc < 0 then return end
	local hit = c / (b + math.sqrt(disc))
	if hit <= length then return hit end
end

local function roll_intercept(unit, mx, my, dx, dy, x, y, radius, extent, now, spec, speed, ramp, launch)
	local tr = state.tracks[unit]
	if not spec or not tr or not tr.running or tr.spd < 35 then
		return ray_entry(x-mx, y-my, dx, dy, radius, extent), x, y
	end
	local cc = H.get_unit_cc_rem(unit, now)
	local release = cc.is_immobile and math.max(cc.hard_cc_rem, cc.root_rem) or 0
	local start, elapsed = 0, launch
	local sx, sy = H.predict_pos(unit, elapsed, now)
	if not sx then return end
	for i = 1, 3 do
		local slow = ramp and ramp > start
		local v = slow and spec.speed or speed
		local last = slow and math.min(ramp, extent) or extent
		local finish = elapsed + (last-start)/v
		if release > elapsed and release < finish then
			finish, last = release, start + (release-elapsed)*v
		end
		local ex, ey = H.predict_pos(unit, finish, now)
		if not ex then return end
		local span = last - start
		local vx = span > 0 and (ex-sx)/span or 0
		local vy = span > 0 and (ey-sy)/span or 0
		local hit = ray_entry(sx-mx-dx*start, sy-my-dy*start, dx-vx, dy-vy, radius, span)
		if hit then return start+hit, sx+vx*hit, sy+vy*hit end
		if last >= extent then return end
		start, elapsed, sx, sy = last, finish, ex, ey
	end
end

function H.find_roll_bodyblocker(me, mx, my, ax, ay, target, roll_r, my_team, now, spec, speed, ramp, contact)
	local dx, dy, len = H.unit_dir(ax - mx, ay - my)
	if len < 1 then return nil end
	local limit = target and ((contact or math.max(0, len - roll_r - H.get_hull(target) + 15)) + 6)
	local launch = now and spec and spec.delay + H.get_ping()
	local best_e, best_d, best_hit, bx, by
	local heroes = H.heroes()
	for i = 1, #heroes do
		local e = heroes[i]
		if e ~= me and e ~= target and e and Entity.IsEntity(e) and Entity.IsHero(e) and Entity.IsAlive(e) and not Entity.IsDormant(e) and Entity.GetTeamNum(e) ~= my_team and not NPC.IsIllusion(e) then
			local ex, ey = H.get_xyz(e)
			if ex then
				local proj = (ex - mx) * dx + (ey - my) * dy
				local hit_w = roll_r + H.get_hull(e)
				local lead, hit = 0, nil
				if limit then
					hit, ex, ey = roll_intercept(e, mx, my, dx, dy, ex, ey, hit_w, limit, now, launch and spec or nil, speed or (spec and spec.speed), ramp, launch)
					if hit and launch then lead = H.roll_contact_time(spec, hit, speed or spec.speed, 0, ramp) end
				else
					hit_w = hit_w - 10
					if launch then
						lead = H.roll_contact_time(spec, math.max(0, math.min(len, proj)), speed or spec.speed, hit_w, ramp)
						if state.tracks[e] then
							ex, ey = H.predict_pos(e, lead, now)
							if ex then proj = (ex - mx) * dx + (ey - my) * dy end
						end
					end
					if ex and proj > 0 and proj < len - 10 and math.abs((ex - mx) * dy - (ey - my) * dx) <= hit_w then
						hit = H.dist2d_xy(mx, my, ex, ey)
					end
				end
				if hit and (not best_hit or hit < best_hit) then
					local cc = H.get_unit_cc_rem(e, now or state.frame_now or 0)
					if not cc.is_invuln or cc.invuln_rem <= lead then
						best_e, best_d, best_hit, bx, by = e, H.dist2d_xy(mx, my, ex, ey), hit, ex, ey
					end
				end
			end
		end
	end
	return best_e, best_d, bx, by
end

local function stone_before_target(target, mx, my, dx, dy, tx, ty, spec, pad, now, launch)
	local ramp, stone = H.roll_stone_contact(mx, my, dx, dy, spec.dist, spec, 0, now)
	if ramp and ramp > 0 then
		local hit = roll_intercept(target, mx, my, dx, dy, tx, ty, pad, ramp, now, spec, spec.speed, nil, launch)
		if hit and hit < ramp then return end
	end
	return ramp, stone
end

local function angle_roll(me, target, now, mx, my, tx, ty, spec, can_drop, pad, cc, plan)
	local dist, dx, dy = plan.dist, plan.dir_x, plan.dir_y
	if dist < pad + 50 then return end
	local bx, by = plan.block_x - mx, plan.block_y - my
	if bx*bx + by*by <= (spec.radius + H.get_hull(plan.blocker))^2 then return end
	local side = by*dx - bx*dy
	local width = math.abs(side)
	local along = bx*dx + by*dy
	local half = pad * 0.84 / dist
	local tr = state.tracks[plan.blocker]
	if (not tr or not tr.running) and along > width and along + width + pad < dist - pad
		and width + along*half < spec.radius then return end
	local team = Entity.GetTeamNum(me)
	local best
	for n = 1, 6 do
		local sn = half * (n <= 2 and 0.5 or n <= 4 and 0.77 or 1)
		if (n%2 == 1) == (side > 0) then sn = -sn end
		local cs = math.sqrt(1 - sn*sn)
		local ux, uy = dx*cs - dy*sn, dy*cs + dx*sn
		local ramp, stone = stone_before_target(target, mx, my, ux, uy, tx, ty, spec, pad, now, spec.delay + H.get_ping())
		local rock = ramp ~= nil or can_drop
		local speed, extent = rock and spec.rock_speed or spec.speed, rock and spec.rock_dist or spec.dist
		local hit, px, py = roll_intercept(target, mx, my, ux, uy, tx, ty, pad, extent, now, spec, speed, ramp, spec.delay + H.get_ping())
		if hit and math.abs((px-mx)*uy - (py-my)*ux) <= pad - 18 then
			local t = H.roll_contact_time(spec, hit, speed, 0, ramp)
			local ax, ay = mx + ux*dist, my + uy*dist
			if (not cc.is_invuln or cc.invuln_rem <= t + 0.05) and (not cc.is_bkb or cc.bkb_rem <= t + 0.05)
				and not (state.util.zones and H.entry_blocked(me, mx + ux*extent, my + uy*extent, false, now, mx, my))
				and not H.find_roll_bodyblocker(me, mx, my, ax, ay, target, spec.radius, team, now, spec, speed, ramp, hit) then
				local p = (px-mx)*ux + (py-my)*uy
				local choice = {
					ok = true, why = "ok", wait = false, aim_x = ax, aim_y = ay, target_x = px, target_y = py,
					dir_x = ux, dir_y = uy, dist = dist, max_dist = extent, t_hit = t, offset = true,
					t_end = H.roll_contact_end(spec, p, speed, pad, ramp), use_rock = rock, existing_rock = ramp ~= nil,
					stone = stone, rock_x = rock and not ramp and mx + ux*160 or nil, rock_y = rock and not ramp and my + uy*160 or nil,
					ramp = ramp, hit_pad = pad, contact = hit,
				}
				if ramp or not rock then return choice end
				if not best then best = choice end
				if state.stones.n == 0 and not state.stones.pending then break end
			end
		end
	end
	return best
end

function H.predict_roll_aim(me, target, now, allow_rock, reserve_override, opts)
	if not me or not target then return { ok = false, why = "dead" } end
	local mx, my = H.get_xyz(me)
	if opts and opts.origin_x and opts.origin_y then mx, my = opts.origin_x, opts.origin_y end
	local tx, ty = H.get_xyz(target)
	if not mx or not tx then return { ok = false, why = "fog" } end
	H.ensure_es_abilities(me)
	local spec = H.get_w_spec(me, state.ab.w)
	local pad = spec.radius + H.get_hull(target) - 15
	local reserve = reserve_override or cfg.stone_reserve or 1
	local can_drop = allow_rock ~= false and H.get_stone_charges(me) > reserve
		and H.is_ability_ready(state.ab.d, 0)
	local ax, ay = tx, ty
	local dx, dy, dist, use_rock, speed, ramp, stone, t_hit
	for i = 1, 5 do
		dx, dy, dist = H.unit_dir(ax - mx, ay - my)
		if dist < 1 then dx, dy = 1, 0 end
		ramp, stone = H.roll_stone_contact(mx, my, dx, dy, dist, spec, pad, now)
		use_rock = ramp ~= nil or can_drop
		speed = use_rock and spec.rock_speed or spec.speed
		t_hit = H.roll_contact_time(spec, dist, speed, pad, ramp)
		if i == 5 or (opts and opts.fixed) then break end
		local px, py = H.predict_pos(target, t_hit, now)
		if not px or math.abs(px-ax) + math.abs(py-ay) < 1 then break end
		ax, ay = px, py
	end
	local max_dist = use_rock and spec.rock_dist or spec.dist
	local cc = H.get_unit_cc_rem(target, now)
	local why, blocker, bx, by, contact
	local fixed = opts and opts.fixed
	if dist > max_dist + pad then
		why = "range"
	elseif (state.util.zones and H.entry_blocked(me, mx + dx * max_dist, my + dy * max_dist, false, now, mx, my))
		or NPC.HasModifier(target, "modifier_faceless_void_chronosphere_freeze")
		or NPC.HasModifier(target, "modifier_enigma_black_hole_pull") then
		why = "zone"
	elseif cc.is_invuln and cc.invuln_rem > t_hit + 0.05 and not (opts and opts.fixed) then
		why = "banish"
	elseif cc.is_bkb and cc.bkb_rem > t_hit + 0.05 then
		why = "bkb"
	else
		if fixed then
			contact = math.max(0, dist-pad)
		else
			contact = roll_intercept(target, mx, my, dx, dy, tx, ty, pad, max_dist, now, spec, speed, ramp, spec.delay + H.get_ping())
		end
		if not contact then
			why = "dodged"
		else
			t_hit = H.roll_contact_time(spec, contact, speed, 0, ramp)
			local ignored
			blocker, ignored, bx, by = H.find_roll_bodyblocker(me, mx, my, ax, ay, target, spec.radius, Entity.GetTeamNum(me), now, spec, speed, ramp, contact)
			if blocker then why = "blocked" end
		end
	end
	local plan = {
		ok = not why, why = why or "ok", wait = why == "zone", aim_x = ax, aim_y = ay, target_x = ax, target_y = ay,
		dir_x = dx, dir_y = dy, dist = dist, max_dist = max_dist, t_hit = t_hit, t_end = H.roll_contact_end(spec, dist, speed, pad, ramp),
		use_rock = use_rock, existing_rock = ramp ~= nil, stone = stone,
		rock_x = use_rock and not ramp and mx + dx * 160 or nil,
		rock_y = use_rock and not ramp and my + dy * 160 or nil,
		blocker = blocker, block_x = bx, block_y = by, ramp = ramp, hit_pad = pad, contact = contact, fixed = fixed,
	}
	if blocker and not fixed then
		return angle_roll(me, target, now, mx, my, tx, ty, spec, can_drop, pad, cc, plan) or plan
	end
	return plan
end

function H.start_roll_watch(me, aim_x, aim_y, target, need_rock, now, is_manual, use_rock, reserve_override, event)
	local mx, my = H.get_xyz(me)
	if not mx then return end
	local dx, dy = H.unit_dir(aim_x - mx, aim_y - my)
	if dx == 0 and dy == 0 then dx = 1 end
	H.ensure_es_abilities(me)
	local spec = H.get_w_spec(me, state.ab.w)
	if is_manual and event and event.kind == "manual" and spec.dist == 800 then
		local talent = NPC.GetAbility(me, "special_bonus_unique_earth_spirit_4")
		if talent and Entity.IsAbility(talent) and (Ability.GetLevel(talent) or 0) > 0 then
			spec.rock_dist = spec.rock_dist * 950 / spec.dist
			spec.dist = 950
		end
	end
	local r = state.roll
	r.watching, r.manual, r.enter_mana = true, is_manual == true, nil
	r.use_rock = use_rock == true or need_rock == true
	r.reserve_override, r.start_at, r.launch_at = reserve_override, now, now + spec.delay
	r.aim_x, r.aim_y, r.dir_x, r.dir_y = aim_x, aim_y, dx, dy
	r.max_dist, r.rock_dist, r.radius = spec.dist, spec.rock_dist, spec.radius
	r.target, r.need_rock, r.rock_dropped = target, need_rock == true, false
	r.event, r.spec, r.owner = event, spec, me
	r.moving, r.blocker, r.hit, r.aborted, r.result = false, nil, nil, nil, nil
	r.saw_phase = false
	r.origin_x, r.origin_y = mx, my
	r.id = (r.id or 0) + 1
	r.mode, r.review = state.active_mode, nil
	r.combo_roll, r.confirmed = not r.manual and r.mode == "COMBO", false
	r.end_at = r.launch_at + H.get_ping() + spec.dist / spec.speed + spec.rock_dist / spec.rock_speed + 0.25
end

function H.observe_roll_contact(me, r, now)
	if r.moving then
		local mx, my = H.get_xyz(me)
		if mx then
			local heroes = H.heroes()
			local best = r.radius + 100
			for i = 1, #heroes do
				local v = heroes[i]
				if v ~= me and Entity.IsEntity(v) and Entity.IsAlive(v) and not Entity.IsDormant(v)
					and Entity.GetTeamNum(v) ~= Entity.GetTeamNum(me) and not NPC.IsIllusion(v)
					and NPC.HasModifier(v, "modifier_earth_spirit_rolling_boulder_stun") then
					local x, y = H.get_xyz(v)
					local d = x and H.dist2d_xy(x, y, mx, my)
					local mod = NPC.GetModifier and NPC.GetModifier(v, "modifier_earth_spirit_rolling_boulder_stun")
					local caster = mod and Modifier and Modifier.GetCaster and Modifier.GetCaster(mod)
					local born = mod and Modifier and Modifier.GetCreationTime and Modifier.GetCreationTime(mod)
					if d and d < best and (not caster or caster == me) and (not born or born <= 0 or born >= r.start_at) then best, r.hit = d, v end
				end
			end
		end
		if r.hit then
			r.result = r.hit == r.target and "hit" or "intercept"
			if H.hud_contact then H.hud_contact(r.hit, now) end
		end
	end
	return r.hit
end

function H.finish_roll_watch(me, r, now, why)
	r.watching, r.result, r.finished_at = false, why, now
	H.observe_roll_contact(me, r, now)
	if not r.manual and r.target then
		if r.hit ~= r.target then
			state.combo.chain = nil
			if r.mode and r.mode == state.active_mode and (r.mode == "COMBO" or r.mode == "INSEC") then
				r.review = { id = r.id, mode = r.mode, at = now, target = r.target, actual = r.hit }
				if r.mode == "INSEC" then state.insec.intercept = r.hit end
			end
		end
		H.trace("roll_result", r.hit and NPC.GetUnitName(r.hit) or "none", "OBS", r.result, now)
	end
end

local function manual_roll_distance(me, r, mx, my, now)
	local spec = r.spec
	local dx, dy, dist = H.unit_dir(r.aim_x - mx, r.aim_y - my)
	if dist < 1 then return false, "short", dist end
	r.dir_x, r.dir_y = dx, dy
	if cfg.manual_w == 1 then return true, "always", dist end
	if spec.rock_dist <= spec.dist or dist <= spec.dist then return false, "short", dist end
	if dist * 2 > spec.dist + spec.rock_dist then return true, "long", dist end
	local heroes, team = H.heroes(), Entity.GetTeamNum(me)
	for i = 1, #heroes do
		local enemy = heroes[i]
		if H.is_valid_enemy_hero(enemy, team) then
			local x, y = H.get_xyz(enemy)
			if x and H.dist2d_xy(r.aim_x, r.aim_y, x, y) <= spec.radius then
				local pad = spec.radius + H.get_hull(enemy) - 15
				local err = H.point_to_seg_dist(x, y, mx, my, mx + dx * spec.dist, my + dy * spec.dist)
				if err > pad and not H.get_unit_cc_rem(enemy, now).is_invuln then
					local px, py = H.predict_pos(enemy, H.roll_contact_time(spec, dist, spec.rock_speed, pad), now)
					if px and H.point_to_seg_dist(px, py, mx, my, mx + dx * spec.rock_dist, my + dy * spec.rock_dist) <= pad
						and H.point_to_seg_dist(px, py, mx, my, mx + dx * spec.dist, my + dy * spec.dist) > pad then
						return true, "hero", dist
					end
				end
			end
		end
	end
	return false, "short", dist
end

local function manual_roll_started(me, r, now, mx, my, phase, rolling, ping)
	local ev = r.event
	if not cfg.manual_assist or cfg.manual_w == 2 or ev.ability ~= state.ab.w or not Entity.IsAbility(ev.ability) then
		r.watching, r.need_rock = false, false
		return false
	end
	if ev.started then
		if not ev.saw_roll and not rolling and not phase and now <= ev.until_at and not r.aborted
			and not H.is_stunned_or_hexed(me) and not H.is_rooted(me) then
			ev.phase_gap = true
			return false
		end
		if (not rolling or ev.saw_roll or r.aborted or r.rock_dropped) and (r.moving or r.rock_dropped or not H.is_rooted(me)) then
			return true
		end
	end
	local pre_blocked = not ev.started and not phase and not rolling and (H.is_silenced(me) or H.is_self_channelling(me))
	if (not ev.started and now > ev.until_at) or H.is_stunned_or_hexed(me) or H.is_rooted(me) or pre_blocked then
		H.trace("manual_w", "point", "SKIP", "unconfirmed", now)
		H.finish_roll_watch(me, r, now, "unconfirmed")
		return false
	end
	if not rolling and not phase then
		r.origin_x, r.origin_y = mx, my
		return false
	end
	local mod = rolling and NPC.GetModifier and NPC.GetModifier(me, K.MOD_ROLL)
	local born = mod and Modifier and Modifier.GetCreationTime and Modifier.GetCreationTime(mod)
	local started = now
	if type(born) == "number" and born > 0 and born <= now then
		if born < ev.order_at - ping - 0.05 then
			H.finish_roll_watch(me, r, now, "stale")
			return false
		end
		started = math.max(ev.order_at, born)
	elseif ev.started and (not ev.phase_gap or now >= r.launch_at) then
		started = r.start_at
	end
	if not ev.started or ev.phase_gap then r.origin_x, r.origin_y = mx, my end
	ev.started, ev.saw_roll = true, rolling
	r.end_at = r.end_at + started - r.start_at
	r.start_at, r.launch_at = started, started + r.spec.delay
	local use, why, dist = manual_roll_distance(me, r, mx, my, now)
	if ev.placed then use, why = false, "other_d" end
	r.use_rock, r.need_rock = use, use
	if cfg.debug_trace then
		H.trace("manual_w", "point", "OBS", why, now,
			string.format(" click=%.0f short=%.0f long=%.0f", dist, r.spec.dist, r.spec.rock_dist))
	end
	return true
end

function H.tick_roll_cast_guard(me, now)
	local r = state.roll
	if not r.watching then return end
	local spec, event = r.spec, r.event
	if not spec or r.owner ~= me or now < r.start_at or now > r.end_at then
		r.watching = false
		return
	end
	local ping, w = H.get_ping(), state.ab.w
	local rolling = H.is_rolling(me)
	local phase = H.is_ab_in_phase(w)
	if phase then r.saw_phase = true end
	if r.combo_roll and not r.confirmed and (phase or rolling) then
		r.confirmed = true
		if cfg.debug_trace then H.trace("combo_w_start", "W", "OBS", phase and "phase" or "rolling", now,
			string.format(" elapsed_ms=%.0f", (now-r.start_at)*1000)) end
	end
	local captured = Input and Input.IsInputCaptured and Input.IsInputCaptured()
	local mx, my, mz = H.get_xyz(me)
	if not mx then r.watching = false return end
	local manual_input = r.manual and event and event.kind == "manual"
	if manual_input and not manual_roll_started(me, r, now, mx, my, phase, rolling, ping) then return end
	if rolling and (now >= r.launch_at or H.dist2d_xy(mx, my, r.origin_x, r.origin_y) > 48) then
		r.moving = true
		return
	end
	if not manual_input and not r.moving and not r.saw_phase and not rolling and not r.aborted and now <= r.launch_at + ping + 0.15
		and w and Entity.IsAbility(w) and Ability.GetCooldown and (Ability.GetCooldown(w) or 0) > 0 then return end
	local escape_roll = event and event.kind == "escape"
	local confirm = (r.combo_roll or escape_roll) and not r.saw_phase and not r.aborted and 0.26 or 0.08
	if r.moving or (now >= r.start_at + ping + confirm and not phase and not rolling) or now > r.launch_at + ping + 0.15 then
		H.finish_roll_watch(me, r, now, r.moving and "ended" or "unconfirmed")
		return
	end
	if r.aborted then return end
	if H.is_stunned_or_hexed(me) or (not r.manual and state.orders.cancelled and (state.orders.cancelled_at or -100) >= r.start_at) then
		r.aborted, r.need_rock = "interrupted", false
		return
	end
	local tgt, reason = r.target, nil
	local lead_drop = manual_input and math.max(0.18, 2 * ping + 0.10) or math.max(0.18, ping + 0.12)
	local drop_at = cfg.roll_late_stone and (r.launch_at - lead_drop) or r.start_at
	local check_drop = r.use_rock and not r.rock_dropped and now >= drop_at and now <= r.launch_at + 0.03
	local offset = manual_input and H.ab_val(state.ab.d, "rolling_offset_distance", 150) or 160
	local manual_deadline = manual_input and math.min(r.launch_at, r.launch_at + math.min(0.15, offset / math.max(spec.speed, 1)) - ping) or nil
	if manual_input and (not check_drop or not (phase or rolling) or now >= manual_deadline) then return end
	local fixed = event and (event.kind == "tp" or event.kind == "stasis")
	local dist = manual_input and spec.dist or H.dist2d_xy(mx, my, r.aim_x, r.aim_y)
	local pad = (tgt and Entity.IsEntity(tgt)) and r.radius + H.get_hull(tgt) - 15 or 0
	if check_drop and state.stones.scan_at ~= now then H.refresh_stones(me, now) end
	local tx, ty, ramp
	if not r.manual and not fixed and tgt and Entity.IsEntity(tgt) and not Entity.IsDormant(tgt) then
		tx, ty = H.get_xyz(tgt)
	end
	if tx then
		ramp = stone_before_target(tgt, mx, my, r.dir_x, r.dir_y, tx, ty, spec, pad, now, math.max(0, r.launch_at-now) + ping)
	else
		ramp = H.roll_stone_contact(mx, my, r.dir_x, r.dir_y, dist, spec, pad, now)
	end
	if event and event.rec and event.rec.cancelled then reason = "cancelled" end
	if event and event.kind == "save" then
		local ally = event.ally
		if state.active_mode ~= "SAVE" or state.auto_target or not cfg.save_roll or not ui.save_key:IsDown()
			or not Entity.IsEntity(ally) or not Entity.IsAlive(ally) or Entity.IsDormant(ally)
			or (event.mod and not NPC.HasModifier(ally, event.mod)) then reason = "save_over"
		elseif H.target_in_zone(ally) or (tgt and Entity.IsEntity(tgt) and H.target_in_zone(tgt)) then reason = "zone" end
	end
	if not r.manual and state.util.zones then
		local extent = (r.use_rock or ramp) and spec.rock_dist or spec.dist
		if H.entry_blocked(me, mx + r.dir_x * extent, my + r.dir_y * extent, false, now) then reason = "zone" end
	end
	if not reason and not r.manual and (cfg.roll_cast_guard or check_drop) and (tgt or fixed) and (now >= r.start_at + 0.04 or check_drop) then
		local speed = (r.use_rock or ramp) and spec.rock_speed or spec.speed
		local extent = (r.use_rock or ramp) and spec.rock_dist or spec.dist
		local base = { speed = spec.speed, delay = math.max(0, r.launch_at - now) }
		local contact = math.max(0, dist - pad)
		if fixed then
			tx, ty = r.aim_x, r.aim_y
		elseif not tx or not Entity.IsAlive(tgt) then
			reason = "lost"
		else
			contact, tx, ty = roll_intercept(tgt, mx, my, r.dir_x, r.dir_y, tx, ty, pad, extent, now, base, speed, ramp, base.delay + ping)
			if not contact then reason = "miss" end
		end
		if not reason then
			local proj = (tx - mx) * r.dir_x + (ty - my) * r.dir_y
			if proj < -90 or H.point_to_seg_dist(tx, ty, mx, my, mx + r.dir_x * extent, my + r.dir_y * extent) > pad + 25 then
				reason = "miss"
			elseif tgt and (not fixed or event.kind == "stasis") and Entity.IsEntity(tgt) then
				local cc = H.get_unit_cc_rem(tgt, now)
				local lead = H.roll_contact_time(base, contact, speed, 0, ramp)
				local end_t = H.roll_contact_end(spec, proj, speed, pad, ramp) - (now - r.start_at)
				if cc.invuln_rem > end_t + 0.03 then reason = "banish"
				elseif cc.bkb_rem > lead + 0.06 then reason = "bkb" end
			end
			if not reason then
				local reach = math.max(1, proj)
				r.blocker = H.find_roll_bodyblocker(me, mx, my, mx + r.dir_x * reach, my + r.dir_y * reach, tgt, r.radius, Entity.GetTeamNum(me), now, base, speed, ramp, contact)
				if r.blocker then reason = "blocked" end
			end
		end
	end
	if reason then
		r.aborted, r.need_rock = reason, false
		if H.hud_hint then H.hud_hint("W", r.blocker and "blocked" or "miss", r.blocker or tgt, now) end
		if not captured and phase and not rolling and not r.manual and (cfg.roll_cast_guard or reason == "zone" or reason == "save_over") and H.order_stop(me) then
			r.stop_sent_at = now
			H.finish_roll_watch(me, r, now, "stop_sent")
			state.combo.next_order_at = math.max(state.combo.next_order_at, now + 0.12 + ping)
			state.insec.next_order_at = math.max(state.insec.next_order_at, now + 0.12 + ping)
		end
		H.trace("roll_guard", "W", "SKIP", reason, now)
		return
	end
	if check_drop and not captured and not H.is_silenced(me) and not H.is_rooted(me)
		and (not (r.combo_roll or escape_roll) or phase or rolling) then
		r.need_rock = not ramp
		if not ramp then
			local reserve = r.reserve_override
			if reserve == nil and r.manual then reserve = 0 end
			if H.place_stone(me, mx + r.dir_x * offset, my + r.dir_y * offset, mz or 0, now, reserve, false) then
				r.rock_dropped, r.need_rock = true, false
				if manual_input then H.trace("manual_w", "point", "CAST", "boost", now) end
			elseif manual_input and not event.failed then
				event.failed = true
				H.trace("manual_w", "point", "SKIP", H.get_stone_charges(me) == 0 and "empty" or "d_busy", now)
			end
		elseif manual_input and not event.reused then
			event.reused = true
			H.trace("manual_w", "point", "OBS", "reuse", now)
		end
	end
end

function H.calc_q_rock_aim(me, target, now, reserve_override)
	if not me or not target then
		return { ok = false, why = "dead" }
	end
	local mx, my = H.get_xyz(me)
	local tx, ty = H.get_xyz(target)
	if not mx or not tx then
		return { ok = false, why = "fog" }
	end
	H.ensure_es_abilities(me)
	local q = state.ab.q
	local q_spec = H.get_q_spec(me, q)
	local ping = H.get_ping()
	local ax, ay = tx, ty
	local t_hit = ping
	for _ = 1, 3 do
		local d_i = H.dist2d_xy(mx, my, ax, ay)
		t_hit = (d_i / q_spec.speed) + ping
		local px, py = H.predict_pos(target, t_hit, now)
		if px then
			ax, ay = px, py
		end
	end
	local udx, udy, dist = H.unit_dir(ax - mx, ay - my)
	if dist < 1 then
		udx, udy = 1, 0
	end
	if dist > (q_spec.rock_dist + q_spec.radius - 20) then
		return { ok = false, why = "range", dist = dist, aim_x = ax, aim_y = ay }
	end
	local cc = H.get_unit_cc_rem(target, now)
	if cc.is_invuln and cc.invuln_rem > (t_hit + 0.05) then
		return { ok = false, why = "banish", dist = dist, aim_x = ax, aim_y = ay, t_hit = t_hit }
	end
	if cc.is_bkb and cc.bkb_rem > (t_hit + 0.05) then
		return { ok = false, why = "bkb", dist = dist, aim_x = ax, aim_y = ay, t_hit = t_hit }
	end
	local sx, sy, _, pending, ent = H.find_stone_near(mx, my, q_spec.search_aoe - 12, true, now)
	if sx then
		return {
			ok = true,
			why = "ok",
			aim_x = ax,
			aim_y = ay,
			need_stone = false,
			existing_stone = true, stone = ent, is_pending = pending,
			stone_x = sx,
			stone_y = sy,
			dist = dist,
			t_hit = t_hit,
		}
	end
	local drop_x = mx + udx * 95
	local drop_y = my + udy * 95
	if not H.can_place_stone(me, drop_x, drop_y, now, reserve_override) then
		return { ok = false, why = "no_stones", dist = dist, aim_x = ax, aim_y = ay }
	end
	return {
		ok = true,
		why = "ok",
		aim_x = ax,
		aim_y = ay,
		need_stone = true,
		existing_stone = false,
		stone_x = drop_x,
		stone_y = drop_y,
		dist = dist,
		t_hit = t_hit,
	}
end

function H.calc_q_unit_kick(me, target, dest_x, dest_y, now)
	if not me or not target then
		return { ok = false, why = "dead" }
	end
	local mx, my, mz = H.get_xyz(me)
	local tx, ty = H.get_xyz(target)
	if not mx or not tx then
		return { ok = false, why = "fog" }
	end
	H.ensure_es_abilities(me)
	local q = state.ab.q
	local q_spec = H.get_q_spec(me, q)
	local d_tgt = H.dist2d_xy(mx, my, tx, ty)
	if d_tgt > q_spec.search_aoe then
		return { ok = false, why = "range", dist = d_tgt }
	end
	local udx, udy = H.unit_dir(dest_x - tx, dest_y - ty)
	if udx == 0 and udy == 0 then
		return { ok = false, why = "bad_dir" }
	end
	local land_x = tx + udx * q_spec.unit_dist
	local land_y = ty + udy * q_spec.unit_dist
	local blocked = false
	if H.find_stone_near(mx, my, q_spec.search_aoe + 10, true, now) then
		blocked = true
	else
		local my_team = Entity.GetTeamNum(me)
		local nearby = (NPCs and type(NPCs.InRadius) == "function") and NPCs.InRadius(Vector(mx, my, mz), q_spec.search_aoe, my_team, Enum.TeamType.TEAM_BOTH, false, true) or {}
		for i = 1, #nearby do
			local u = nearby[i]
			if u ~= target and H.is_kickable_unit(u, me) then
				local ux, uy = H.get_xyz(u)
				if ux and (H.is_petrified(u) or H.dist2d_xy(mx, my, ux, uy) < d_tgt) then
					blocked = true
					break
				end
			end
		end
	end
	if not blocked then
		return {
			ok = true,
			mode = "ground",
			cast_x = tx + udx * 250,
			cast_y = ty + udy * 250,
			land_x = land_x,
			land_y = land_y,
			why = "ok",
		}
	end
	local mdx, mdy = H.unit_dir(tx - mx, ty - my)
	local dot = mdx * udx + mdy * udy
	if dot >= 0.819 and d_tgt <= (q_spec.cast_range + H.get_hull(target)) then
		return {
			ok = true,
			mode = "unit",
			target = target,
			land_x = land_x,
			land_y = land_y,
			why = "ok",
		}
	end
	return {
		ok = false,
		mode = "reposition",
		stand_x = tx - udx * 105,
		stand_y = ty - udy * 105,
		land_x = land_x,
		land_y = land_y,
		why = "blocked_by_unit_or_stone",
	}
end

function H.calc_e_pull_plan(me, target, now, target_cc_rem, reserve_override, only_stone, interrupt)
	if not me or not target then
		return { ok = false, why = "dead" }
	end
	local mx, my = H.get_xyz(me)
	local tx, ty = H.get_xyz(target)
	if not mx or not tx then
		return { ok = false, why = "fog" }
	end
	local ts = tonumber(now) or 0
	H.ensure_es_abilities(me)
	local e = state.ab.e
	local d = state.ab.d
	local e_spec = H.get_e_spec(me, e)
	local d_range = H.get_d_range(me, d)
	local e_range = math.min(e_spec.stone_range, d_range)
	local ping = H.get_ping()
	local hull = H.get_hull(target)
	local hit_w = interrupt and (e_spec.radius - 10) or (e_spec.radius + hull - 15)
	local cc_rem = tonumber(target_cc_rem) or 0
	local ptx, pty = tx, ty
	if cc_rem <= 0.1 and not interrupt then
		local d_est = H.dist2d_xy(mx, my, tx, ty)
		local t_est = e_spec.cast_point + ping + math.min(0.25, d_est / e_spec.pull_speed * 0.25)
		local lx, ly = H.predict_pos(target, t_est, ts)
		if lx then
			ptx, pty = lx, ly
		end
	end
	local st = state.stones
	local function check_existing_stone(sx, sy, is_pending, ent)
		local sd = H.dist2d_xy(mx, my, sx, sy)
		if interrupt and (is_pending or not ent or sd < 70 or Entity.IsDormant(ent)) then return nil end
		if sd > e_spec.stone_range then
			return nil
		end
		local perp = H.point_to_seg_dist(ptx, pty, sx, sy, mx, my)
		if perp > hit_w then
			return nil
		end
		local sdx, sdy = H.unit_dir(sx - mx, sy - my)
		local proj_s = sd
		local proj_t = (ptx - mx) * sdx + (pty - my) * sdy
		local travel_dist = (proj_s <= proj_t) and 0 or math.max(0, proj_s - proj_t)
		local travel_t = (travel_dist / e_spec.pull_speed) + e_spec.cast_point + ping
		local contact
		if interrupt then
			local pad = math.sqrt(math.max(0, (e_spec.radius - 20)^2 - perp*perp))
			contact = e_spec.cast_point + ping + math.max(0, travel_dist - pad) / e_spec.pull_speed
		end
		local chain = state.combo.chain
		local last_window = ent and chain and chain.ent == ent and chain.action == "Q"
			and chain.target == target and (e_spec.stone_range - sd) / math.max(chain.speed, 1) <= ping + e_spec.cast_point + 0.10
			and (cc_rem - travel_t) <= 0.35 + e_spec.cast_point
		local wait = cfg.chain_cc and cc_rem > travel_t + 0.12 and not last_window
		return {
			ok = not wait, wait = wait, wait_sec = wait and cc_rem - travel_t or nil,
			stone_x = sx, stone_y = sy, stone = ent, target = target, need_stone = false, existing_stone = true,
			is_pending = is_pending, travel_t = travel_t, contact_t = contact, why = wait and "wait_chain_cc" or "ok",
		}
	end
	local best
	for i = 1, st.n do
		local s = st.list[i]
		if not only_stone or s.ent == only_stone then
			local hit = check_existing_stone(s.x, s.y, false, s.ent)
			if hit and (not best or (hit.ok and not best.ok) or (hit.ok == best.ok and (hit.contact_t or hit.travel_t) < (best.contact_t or best.travel_t))) then
				best = hit
			end
		end
	end
	if best and (not interrupt or best.contact_t <= e_spec.cast_point + ping + 0.19
		or not H.can_place_stone(me, best.stone_x, best.stone_y, ts, reserve_override)) then return best end
	if only_stone then return { ok = false, why = "no_stones" } end
	if st.pending and ts >= st.pending.at and ts < st.pending.expire_at then
		local hit = check_existing_stone(st.pending.x, st.pending.y, true)
		if hit then return hit end
	end
	local udx, udy, d_tgt = H.unit_dir(ptx - mx, pty - my)
	if udx == 0 and udy == 0 then
		udx = 1
	end
	if d_tgt > (e_range + hit_w) then
		return { ok = false, why = "range", dist = d_tgt }
	end
	local drop_d = math.min(d_tgt + 130, e_range - 20)
	local sx = mx + udx * drop_d
	local sy = my + udy * drop_d
	if H.point_to_seg_dist(ptx, pty, sx, sy, mx, my) > hit_w then
		return { ok = false, why = "range", dist = d_tgt }
	end
	local travel_t = math.max(0, H.dist2d_xy(sx, sy, ptx, pty)) / e_spec.pull_speed + e_spec.cast_point + ping
	if cfg.chain_cc and cc_rem > (travel_t + 0.12) then
		return { ok = false, wait = true, wait_sec = cc_rem - travel_t, stone_x = sx, stone_y = sy, travel_t = travel_t, need_stone = true, why = "wait_chain_cc" }
	end
	if interrupt and st.pending and ts >= st.pending.at and ts < st.pending.expire_at
		and H.dist2d_xy(st.pending.x, st.pending.y, sx, sy) < 140 then return best or { ok = false, why = "pending" } end
	if not H.can_place_stone(me, sx, sy, ts, reserve_override) then
		return best or { ok = false, why = "no_stones" }
	end
	return { ok = true, target = target, stone_x = sx, stone_y = sy, need_stone = true, existing_stone = false, travel_t = travel_t, why = "ok" }
end

function H.cancel_manual_attempt(now, stop, move, keep_roll)
	local ord, rec = state.orders, state.util.check_interrupt
	local soft = move and (cfg.auto_interrupt or cfg.save_auto) and not state.active_mode and not state.roll.watching
		and (not rec or (rec.grip and rec.grab and not rec.mode))
	ord.idle_move = soft and (not ord.override_at or now < ord.override_at or now - ord.override_at >= 0.20) or nil
	if not soft then
		ord.revision = (ord.revision or 0) + 1
		ord.override_at, ord.override_why = now, move and "mode_move" or stop and "manual_stop" or "manual_cast"
	end
	state.escape.lift, state.escape.wind_source, state.escape.turn, state.escape.after = nil, nil, nil, nil
	state.orders.last_manual_at = now
	if not keep_roll then state.roll.watching = false end
	state.roll.review, state.insec.intercept = nil, nil
	state.combo.chain = nil
	state.creep_hint = nil
	if state.trade then state.trade.done = true end
	if stop then
		state.orders.cancelled = true
		state.orders.cancelled_at = now
		state.insec.kicked_target = nil
	end
end

local function track_input_q(me, data, now)
	local o, ab, u = data.order, data.ability, Enum.UnitOrder
	local unit = o == u.DOTA_UNIT_ORDER_CAST_TARGET
	if o == u.DOTA_UNIT_ORDER_ATTACK_TARGET or o == u.DOTA_UNIT_ORDER_CAST_NO_TARGET or unit or o == u.DOTA_UNIT_ORDER_CAST_POSITION
		or o == u.DOTA_UNIT_ORDER_STOP or o == u.DOTA_UNIT_ORDER_HOLD_POSITION
		or o == u.DOTA_UNIT_ORDER_MOVE_TO_POSITION or (u.DOTA_UNIT_ORDER_MOVE_TO_TARGET and o == u.DOTA_UNIT_ORDER_MOVE_TO_TARGET) then
		state.orders.q_input = nil
	end
	if not ab or not Entity.IsAbility(ab) or (not unit and o ~= u.DOTA_UNIT_ORDER_CAST_POSITION) then return end
	if Ability.GetName(ab) ~= K.AB_Q then return end
	H.ensure_es_abilities(me)
	if ab ~= state.ab.q or (data.identifier and data.identifier ~= "" and data.identifier ~= "unknown") then return end
	if not H.is_ability_ready(ab, NPC.GetMana(me) or 0) or H.is_silenced(me) or H.is_stunned_or_hexed(me) then return end
	local target = unit and data.target or nil
	local wait = 0.32 + H.get_ping()
	if target and Entity.IsEntity(target) then
		local mx, my = H.get_xyz(me)
		local x, y = H.get_xyz(target)
		local ms = NPC.GetMoveSpeed and NPC.GetMoveSpeed(me) or 300
		if x and mx then wait = wait + math.min(1.45, math.max(0, H.dist2d_xy(mx, my, x, y) - H.get_q_spec(me, ab).cast_range) / math.max(ms, 100)) end
	end
	if not Ability.GetCooldown or (Ability.GetCooldown(ab) or 0) <= 0 then
		state.orders.override_at = now
		state.orders.q_input = { ab = ab, target = target, at = now, until_at = now + wait }
	end
	if cfg.debug_trace then
		local name = target and Entity.IsEntity(target) and (not Entity.IsNPC or Entity.IsNPC(target)) and NPC.GetUnitName(target)
		H.trace("input_q", name or (unit and "unit" or "ground"), "OBS", unit and "unit" or "point", now)
	end
end

function H.input_q_busy(now)
	local q = state.orders.q_input
	if not q then return false end
	if now < q.at or now >= q.until_at or not Entity.IsAbility(q.ab)
		or (q.target and (not Entity.IsEntity(q.target) or not Entity.IsAlive(q.target) or Entity.IsDormant(q.target)))
		or (Ability.GetCooldown and (Ability.GetCooldown(q.ab) or 0) > 0) then
		state.orders.q_input = nil
		return false
	end
	return true
end

function H.resume_grip_move(me, now, blocked)
	local ord = state.orders
	local rec = ord.grip_move
	if not rec then return end
	if state.active_mode or blocked or (rec.pull and not cfg.save_auto) or (not rec.pull and not cfg.auto_interrupt) or not rec.move_until or ord.serial ~= rec.serial
		or (ord.revision or 0) ~= rec.revision or now < rec.sent_at or now > rec.move_until + 0.12 then
		ord.grip_move = nil
		return
	end
	if now < rec.move_until then
		if rec.pull and state.save.effect == rec and not rec.used and Entity.IsAbility(rec.ability)
			and (not Ability.GetCooldown or (Ability.GetCooldown(rec.ability) or 0) <= 0) then return end
		if state.util.check_interrupt == rec and not rec.silence_at and not rec.used then return end
	end
	ord.grip_move = nil
	if H.is_self_channelling(me) or H.is_rolling(me) then return end
	local sent = H.issue_order(me, Enum.UnitOrder.DOTA_UNIT_ORDER_MOVE_TO_POSITION, nil, rec.move_pos, nil, false, false)
	if cfg.debug_trace then H.trace("grip_move", "ground", sent and "CAST" or "SKIP", "resume", now) end
end

local function track_manual_roll(me, data, now)
	local ab, pos = data.ability, data.position
	local r = state.roll
	if ab ~= H.ensure_es_abilities(me).w then return end
	if r.watching and r.owner == me and (r.moving or r.rock_dropped or H.is_rolling(me)
		or H.is_ab_in_phase(ab) or (r.manual and r.event and r.event.started)) then return end
	if not cfg.manual_assist or cfg.manual_w == 2 or not pos or not pos.x or not pos.y then return end
	if Input.IsInputCaptured() or H.is_stunned_or_hexed(me) or H.is_silenced(me) or H.is_rooted(me)
		or H.is_rolling(me) or not H.is_ability_ready(ab, NPC.GetMana(me) or 0)
		or (Ability.GetCooldown and (Ability.GetCooldown(ab) or 0) > 0) then
		H.trace("manual_w", "point", "SKIP", "not_ready", now)
		return
	end
	local mx, my = H.get_xyz(me)
	if not mx or H.dist2d_xy(mx, my, pos.x, pos.y) < 1 then return end
	state.orders.last_attack = nil
	H.cancel_manual_attempt(now, false)
	state.orders.cancelled = false
	H.start_roll_watch(me, pos.x, pos.y, nil, false, now, true, false, 0,
		{ kind = "manual", ability = ab, order_at = now, until_at = now + H.get_ping() + 0.60 })
	H.trace("manual_w", "point", "OBS", "input", now)
end

function H.on_prepare_unit_orders(data)
	if not data then
		return true
	end
	if state.orders.internal or data.identifier == K.ORDER_TAG or (data.queue == true and not state.save.watch and not state.save.walk_to) then
		return true
	end
	if not cfg.enable or not state.is_hero_active then
		return true
	end
	local me = Heroes and type(Heroes.GetLocal) == "function" and Heroes.GetLocal() or nil
	if not me or NPC.GetUnitName(me) ~= K.HERO_NAME or (not Entity.IsAlive(me)) then
		return true
	end
	if (data.npc ~= nil and data.npc ~= me) or (data.player and data.player ~= Players.GetLocal()) then
		return true
	end
	if data.npc == nil and data.ability and Entity.IsAbility(data.ability) and Ability.GetOwner then
		local owner = Ability.GetOwner(data.ability)
		if owner and owner ~= me then return true end
	end
	local u, o = Enum and Enum.UnitOrder, data.order
	if not u or not o then
		return true
	end
	local action_order = o == u.DOTA_UNIT_ORDER_MOVE_TO_POSITION
		or (u.DOTA_UNIT_ORDER_MOVE_TO_TARGET and o == u.DOTA_UNIT_ORDER_MOVE_TO_TARGET)
		or (u.DOTA_UNIT_ORDER_ATTACK_MOVE and o == u.DOTA_UNIT_ORDER_ATTACK_MOVE)
		or o == u.DOTA_UNIT_ORDER_ATTACK_TARGET
		or o == u.DOTA_UNIT_ORDER_CAST_POSITION
		or o == u.DOTA_UNIT_ORDER_CAST_TARGET
		or (u.DOTA_UNIT_ORDER_CAST_TARGET_TREE and o == u.DOTA_UNIT_ORDER_CAST_TARGET_TREE)
		or o == u.DOTA_UNIT_ORDER_CAST_NO_TARGET
		or (u.DOTA_UNIT_ORDER_CAST_TOGGLE and o == u.DOTA_UNIT_ORDER_CAST_TOGGLE)
		or o == u.DOTA_UNIT_ORDER_STOP
		or o == u.DOTA_UNIT_ORDER_HOLD_POSITION
		or (u.DOTA_UNIT_ORDER_CONTINUE and o == u.DOTA_UNIT_ORDER_CONTINUE)
		or (u.DOTA_UNIT_ORDER_PATROL and o == u.DOTA_UNIT_ORDER_PATROL)
	if not action_order then
		return true
	end
	if data.ability and Entity and Entity.IsAbility(data.ability) and Ability.GetName(data.ability) == "item_power_treads" then
		return true
	end
	local now = (GameRules and type(GameRules.GetGameTime) == "function") and GameRules.GetGameTime() or 0
	local ord = state.orders
	state.save.walk_to = nil
	if data.queue == true then
		state.save.watch, ord.grip_move = nil, nil
		if state.save.effect then state.save.effect.move_until = nil end
		return true
	end
	local rec = state.util.check_interrupt
	if not rec and state.save.effect and state.save.effect.pull then rec = state.save.effect end
	ord.grip_move = nil
	if rec and rec.move_until and now >= rec.sent_at and now < rec.move_until and rec.serial == ord.serial
		and rec.revision == (ord.revision or 0) and not rec.used and not rec.silence_at and not state.active_mode
		and ((rec.pull and cfg.save_auto) or (not rec.pull and cfg.auto_interrupt)) and data.npc == me and data.order == Enum.UnitOrder.DOTA_UNIT_ORDER_MOVE_TO_POSITION
		and data.position and data.position.x and data.position.y and not Input.IsInputCaptured()
		and (not data.identifier or data.identifier == "") and data.orderIssuer ~= Enum.PlayerOrderIssuer.DOTA_ORDER_ISSUER_PASSED_UNIT_ONLY
		and state.ab.e and Entity.IsAbility(state.ab.e) and (not Ability.GetCooldown or (Ability.GetCooldown(state.ab.e) or 0) <= 0) then
		if cfg.debug_trace and not rec.move_pos then H.trace("grip_move", "ground", "OBS", "windup", now) end
		rec.move_pos = Vector(data.position.x, data.position.y, data.position.z or 0)
		ord.grip_move = rec
		return false
	end
	if state.save.watch then
		state.save.watch.move_until = nil
		state.save.watch = nil
	end
	if data.order == Enum.UnitOrder.DOTA_UNIT_ORDER_CAST_POSITION and data.ability and Entity.IsAbility(data.ability)
		and (data.npc == me or (not data.npc and Ability.GetOwner and Ability.GetOwner(data.ability) == me))
		and data.position and (not data.identifier or data.identifier == "" or data.identifier == "unknown") then
		local name = Ability.GetName(data.ability)
		for i=1,#K.BLINK_NAMES do
			if name == K.BLINK_NAMES[i] then
				local x, y = H.get_xyz(me)
				local p = data.position
				if x and p.x and p.y and H.dist2d_xy(x, y, p.x, p.y) > 80
					and (not Item or not Item.IsItemEnabled or Item.IsItemEnabled(data.ability))
					and (not Ability.GetCooldown or (Ability.GetCooldown(data.ability) or 0) <= 0)
					and not H.is_muted(me) and not H.is_rooted(me) and not H.is_stunned_or_hexed(me) then
					H.watch_fight_blink(nil, p.x, p.y, now, "manual_blink", data.ability, x, y)
				end
				break
			end
		end
	end
	track_input_q(me, data, now)
	local local_order = (not data.identifier or data.identifier == "" or data.identifier == "unknown")
		and data.orderIssuer ~= Enum.PlayerOrderIssuer.DOTA_ORDER_ISSUER_PASSED_UNIT_ONLY
	if data.ability and Entity.IsAbility(data.ability) then
		local name = Ability.GetName(data.ability)
		if cfg.manual_assist and cfg.manual_w ~= 2 and local_order and o == u.DOTA_UNIT_ORDER_CAST_POSITION and name == K.AB_W then
			track_manual_roll(me, data, now)
			return true
		end
		local r = state.roll
		if name == K.AB_D then
			if observe_d_cast(me, o, data.ability, data.position, data.target, now)
				and r.watching and r.manual and r.event and r.event.kind == "manual" then
				r.use_rock, r.need_rock = false, false
				r.event.placed = true
				H.trace("manual_w", "point", "OBS", "other_d", now)
			end
		elseif name == K.AB_W and r.watching and r.manual and r.event and r.event.kind == "manual" then
			r.watching = false
		end
	end
	do
		local r = state.roll
		if local_order and r.watching and r.manual and r.event and r.event.kind == "manual"
			and not r.event.started and not H.is_rolling(me)
			and (o == u.DOTA_UNIT_ORDER_ATTACK_TARGET
				or (u.DOTA_UNIT_ORDER_ATTACK_MOVE and o == u.DOTA_UNIT_ORDER_ATTACK_MOVE)
				or (u.DOTA_UNIT_ORDER_PATROL and o == u.DOTA_UNIT_ORDER_PATROL)) then
			r.watching, r.need_rock = false, false
		end
	end
	local stop = o == u.DOTA_UNIT_ORDER_STOP or o == u.DOTA_UNIT_ORDER_HOLD_POSITION
	local move = o == u.DOTA_UNIT_ORDER_MOVE_TO_POSITION or (u.DOTA_UNIT_ORDER_MOVE_TO_TARGET and o == u.DOTA_UNIT_ORDER_MOVE_TO_TARGET)
	if not local_order or (data.identifier == "unknown" and not ((stop or move) and state.roll.watching and state.roll.manual)) then
		H.observe_external(me, data, now)
		return true
	end
	state.orders.last_attack = nil
	if stop or move then
		local keep = move and state.roll.watching and state.roll.manual and H.is_rolling(me)
		H.cancel_manual_attempt(now, true, move, keep)
		return true
	end
	local user_at = state.last_user_input_at
	if not user_at or now < user_at or now - user_at > 0.20 or data.orderIssuer == Enum.PlayerOrderIssuer.DOTA_ORDER_ISSUER_PASSED_UNIT_ONLY then
		return true
	end
	if (o == u.DOTA_UNIT_ORDER_ATTACK_TARGET or (u.DOTA_UNIT_ORDER_ATTACK_MOVE and o == u.DOTA_UNIT_ORDER_ATTACK_MOVE))
		and state.util.check_interrupt and state.util.check_interrupt.grip then
		H.cancel_manual_attempt(now, true)
		state.orders.override_why = "manual_attack"
		return true
	end
	if data.ability then
		H.cancel_manual_attempt(now, false)
		state.orders.cancelled = false
	end
	local ab = data.ability
	if data.order ~= Enum.UnitOrder.DOTA_UNIT_ORDER_CAST_POSITION then
		if ab and Entity and Entity.IsAbility(ab) then
			state.roll.watching = false
		end
		return true
	end
	if not ab or not Entity or not Entity.IsAbility(ab) then
		return true
	end
	local ab_name = Ability.GetName(ab)
	state.roll.watching = false
	if ab_name == K.AB_D then
		return true
	end
	if not cfg.manual_assist then
		return true
	end
	if ab_name ~= K.AB_Q and ab_name ~= K.AB_E then
		return true
	end
	local mana = (NPC and type(NPC.GetMana) == "function") and NPC.GetMana(me) or 9999
	if not H.is_ability_ready(ab, mana) then
		return true
	end
	if NPC and type(NPC.IsStunned) == "function" and NPC.IsStunned(me) then
		return true
	end
	if NPC and type(NPC.IsSilenced) == "function" and NPC.IsSilenced(me) then
		return true
	end
	if Enum and Enum.ModifierState and Enum.ModifierState.MODIFIER_STATE_HEXED ~= nil and NPC and type(NPC.HasState) == "function" and NPC.HasState(me, Enum.ModifierState.MODIFIER_STATE_HEXED) then
		return true
	end
	local pos = data.position
	if not pos then
		return true
	end
	local mx, my, mz = H.get_xyz(me)
	if not mx then
		return true
	end
	H.get_es_abilities(me)
	if ab ~= state.ab.q and ab ~= state.ab.e then return true end
	H.refresh_stones(me, now)
	if ab_name == K.AB_Q then
		local q_spec = H.get_q_spec(me, ab)
		if H.find_stone_near(mx, my, q_spec.search_aoe, true, now)
			or H.find_stone_near(pos.x, pos.y, q_spec.search_aoe, true, now)
			or H.grab_at_point(me, pos.x, pos.y, now) then
			return true
		end
		if NPCs and type(NPCs.InRadius) == "function" then
			local my_team = Entity.GetTeamNum(me)
			local near_u = NPCs.InRadius(Vector(mx, my, mz), q_spec.search_aoe, my_team, Enum.TeamType.TEAM_BOTH, false, true)
			if type(near_u) == "table" then
				for i = 1, #near_u do
					if H.is_kickable_unit(near_u[i], me) then
						return true
					end
				end
			end
		end
		local udx, udy = H.unit_dir(pos.x - mx, pos.y - my)
		if udx == 0 and udy == 0 then
			return true
		end
		local sx, sy = mx + udx * 115, my + udy * 115
		if H.place_stone(me, sx, sy, mz or 0, now, 0, false) then
			H.trace("input_q", "ground", "OBS", "assist_d", now)
			return not H.order_cast_pos(me, ab, pos.x, pos.y, pos.z or 0, true)
		end
		return true
	end
	if ab_name == K.AB_E then
		if H.find_stone_near(pos.x, pos.y, 200, true, now) then
			return true
		end
		local sx, sy = pos.x, pos.y
		local d_range = math.min(H.get_d_range(me, state.ab.d), H.get_e_spec(me, ab).stone_range)
		local udx, udy, d_len = H.unit_dir(sx - mx, sy - my)
		if d_len > (d_range - 15) and d_len > 0.001 then
			sx = mx + udx * (d_range - 15)
			sy = my + udy * (d_range - 15)
			if H.find_stone_near(sx, sy, 200, true, now) then
				return true
			end
		end
		if H.place_stone(me, sx, sy, pos.z or 0, now, 0, false) then
			return not H.order_cast_pos(me, ab, sx, sy, pos.z or 0, true)
		end
		return true
	end
	return true
end

function H.refresh_ms_cache()
	local mc = state.ms_cache
	if not mc or not mc.dirty then
		return
	end
	local function fill_set(w, defaults)
		local out = {}
		if w and type(w.ListEnabled) == "function" then
			local list = w:ListEnabled()
			if type(list) == "table" then
				for i = 1, #list do
					out[list[i]] = true
				end
				return out
			end
		end
		if type(defaults) == "table" then
			for i = 1, #defaults do
				if defaults[i][3] then
					out[defaults[i][1]] = true
				end
			end
		end
		return out
	end
	local function fill_list(w, defaults)
		local out = {}
		if w and type(w.ListEnabled) == "function" then
			local list = w:ListEnabled()
			if type(list) == "table" then
				for i = 1, #list do
					out[#out + 1] = list[i]
				end
				return out
			end
		end
		if type(defaults) == "table" then
			for i = 1, #defaults do
				if defaults[i][3] then
					out[#out + 1] = defaults[i][1]
				end
			end
		end
		return out
	end
	mc.ab = fill_set(ui.combo_abilities, K.MS_DEFAULTS.abilities)
	mc.items = fill_set(ui.combo_items, K.MS_DEFAULTS.combo_items)
	mc.escape = fill_set(ui.escape_items, K.MS_DEFAULTS.escape_items)
	mc.neutrals = fill_set(ui.neutral_items, K.MS_DEFAULTS.neutral_items)
	mc.linken = fill_list(ui.linken_items, K.MS_DEFAULTS.linken_items)
	mc.poppers = {}
	for i = 1, #mc.linken do mc.poppers[mc.linken[i]] = true end
	mc.dirty = false
end

function H.ms_enabled(cache_key, id)
	H.refresh_ms_cache()
	local tbl = state.ms_cache[cache_key]
	if not tbl then
		return false
	end
	return tbl[id] == true
end

function H.is_ab_enabled(id)
	return H.ms_enabled("ab", id)
end

function H.is_combo_item_enabled(id)
	return H.ms_enabled("items", id)
end

function H.is_neutral_enabled(id)
	return H.ms_enabled("neutrals", id)
end

function H.get_linken_order()
	H.refresh_ms_cache()
	return state.ms_cache.linken
end

function H.item_permission(name)
	local entry = K.HUD_INV_ITEMS[name]
	if not entry or entry.neutral then return 0 end
	H.refresh_ms_cache()
	local id = entry.item
	return (state.ms_cache.items[id] and 2 or 0) + (state.ms_cache.poppers[id] and 1 or 0)
		+ (state.ms_cache.escape[id] and 4 or 0)
end

function H.toggle_item_permission(name, enable)
	local entry = K.HUD_INV_ITEMS[name]
	if not entry or entry.neutral then return false end
	local id = entry.item
	local old = H.item_permission(name)
	if (old > 0) == enable then return true end
	local restore = 0
	if enable then
		restore = tonumber(H.upd_kv_get("roles_" .. id, 0)) or 0
		if restore < 1 or restore > 7 or restore ~= math.floor(restore) then
			restore = entry.escape and 4 or (entry.w == "linken_items" and 1 or 2)
		end
	else
		H.upd_kv_set("roles_" .. id, old)
	end
	if entry.w == "combo_items" then ui.combo_items:Set(id, restore % 4 >= 2) end
	if entry.linken then ui.linken_items:Set(id, restore % 2 == 1) end
	if entry.escape then ui.escape_items:Set(id, restore >= 4) end
	H.invalidate_ms_cache()
	if type(refresh_disabled) == "function" then refresh_disabled() end
	return (H.item_permission(name) > 0) == enable
end

function H.find_hero_item(me, base_id)
	if not me or not NPC or type(NPC.GetItem) ~= "function" then
		return nil, nil
	end
	if base_id == "item_dagon" then
		local names = K.DAGON_NAMES
		for i = 1, #names do
			local it = NPC.GetItem(me, names[i], true)
			if it then
				return it, names[i]
			end
		end
		return nil, nil
	end
	if base_id == "item_blink" then
		local names = K.BLINK_NAMES
		for i = 1, #names do
			local it = NPC.GetItem(me, names[i], true)
			if it then
				return it, names[i]
			end
		end
		return nil, nil
	end
	local it = NPC.GetItem(me, base_id, true)
	if it then
		return it, base_id
	end
	return nil, nil
end

function H.get_item_charges(it)
	if not it then
		return 0
	end
	if Item and type(Item.GetCurrentCharges) == "function" then
		local c = Item.GetCurrentCharges(it)
		if type(c) == "number" and c >= 0 then
			return c
		end
	end
	if Ability and type(Ability.GetCurrentCharges) == "function" then
		local c = Ability.GetCurrentCharges(it)
		if type(c) == "number" and c >= 0 then
			return c
		end
	end
	return 0
end

local style_damage_items = {
	item_diffusal_blade = true, item_disperser = true, item_harpoon = true,
	item_spirit_vessel = true, item_urn_of_shadows = true, item_essence_distiller = true,
	item_shivas_guard = true, item_veil_of_discord = true, item_ethereal_blade = true,
	item_nullifier = true, item_blood_grenade = true, item_dagon = true, item_dagon_2 = true,
	item_dagon_3 = true, item_dagon_4 = true, item_dagon_5 = true,
}

function H.item_leaves_combo_mana(me, it, mana)
	if state.active_mode ~= "COMBO" or me ~= state.ab.owner then return true end
	local cost = H.ability_mana(it, 0)
	if cost <= 0 then return true end
	if cost > mana then return false end
	local target = state.combo.target
	if not target or not Entity.IsEntity(target) or Entity.IsDormant(target) then return true end
	local ab, roll = state.ab, state.roll
	if cfg.play_style ~= 0 and style_damage_items[Ability.GetName(it)] and H.is_ab_enabled(K.AB_W)
		and not roll.watching and H.is_ability_ready(ab.w, mana) then
		local escape = H.ability_mana(ab.w, 50)
		if cfg.play_style == 2 and H.is_ab_enabled(K.AB_E) and H.is_ability_ready(ab.e, mana) then
			escape = escape + H.ability_mana(ab.e, 75)
		end
		if mana - cost < escape then return false end
	end
	if mana - cost < H.ability_mana(ab.q, 100) + H.ability_mana(ab.f, 150) + H.ability_mana(ab.w, 50)
		and mana - cost < H.kick_budget(me, target, mana, state.frame_now) then
		local name = Ability.GetName(it)
		return H.get_hp_pct(me) < 0.30 and (name == "item_black_king_bar" or name == "item_minotaur_horn"
			or name == "item_bloodstone" or name == "item_guardian_greaves" or name == "item_mekansm")
	end
	if not H.is_ab_enabled(K.AB_R) or not H.is_ability_ready(ab.r, mana) or H.is_silenced(me) then return true end
	local rc = H.ability_mana(ab.r, 100)
	if mana < rc or H.get_mag_rem(target, state.frame_now) > 1.5 then return true end
	local mx, my = H.get_xyz(me)
	local tx, ty = H.get_xyz(target)
	if not mx or not tx then return true end
	local d = H.dist2d_xy(mx, my, tx, ty)
	local reserve = rc
	if d > H.ab_val(ab.r, "cast_radius", 350) then
		if roll.watching then
			if roll.target ~= target or roll.aborted then return true end
		else
			if H.is_rooted(me) or not H.is_ab_enabled(K.AB_W) or not H.is_ability_ready(ab.w, mana) then return true end
			local w = H.get_w_spec(me, ab.w)
			if d > w.rock_dist + w.radius then return true end
			reserve = rc + H.ability_mana(ab.w, 50)
			if reserve > mana then return true end
		end
	end
	if mana - cost >= reserve then return true end
	return Ability.GetName(it) == "item_black_king_bar" and H.get_hp_pct(me) < 0.30
end

local function urn_ready(me, now)
	local until_at = state.orders.urn_until
	if not until_at then return true end
	if now < until_at then return false end
	local sent = state.orders.item_sent
	if not sent or not state.frame_in_update or now >= until_at + 10 then return true end
	for i = 1, #K.DOT_ITEM_IDS do
		local it = H.find_hero_item(me, K.DOT_ITEM_IDS[i])
		local rec = it and sent[it]
		if rec and rec.actor == me and rec.at <= now then
			if Ability.GetCooldown and (Ability.GetCooldown(it) or 0) > 0 then
				rec.cooldown = true
				return false
			end
			if not rec.cooldown and now - rec.at < ((state.active_mode and rec.attempt == state.hud.seq) and 2.5 or 0.65) then return false end
		end
	end
	return true
end

local function immunity_blocked(me, name, sent)
	if H.is_debuff_immune(me) or NPC.HasModifier(me, "modifier_black_king_bar_immune")
		or NPC.HasModifier(me, "modifier_item_minotaur_horn") then return true end
	if not sent or not state.frame_in_update then return false end
	local other = H.find_hero_item(me, name == "item_black_king_bar" and "item_minotaur_horn" or "item_black_king_bar")
	local rec = other and sent[other]
	if not rec or rec.actor ~= me then return false end
	local age = state.frame_now - rec.at
	return age >= 0 and age < 0.16 + 2 * H.get_ping()
end

function H.is_item_ready(me, it, mana, need_charges, urgent_stun)
	if not me or not it or not Entity or not Entity.IsEntity(it) or not Entity.IsAbility(it) then
		return false
	end
	if Item and type(Item.IsItemEnabled) == "function" and Item.IsItemEnabled(it) == false then
		return false
	end
	if not Ability then
		return false
	end
	local sent = state.orders.item_sent
	local rec = sent and sent[it]
	if rec and state.frame_in_update then
		local age = state.frame_now - rec.at
		local same = state.active_mode and rec.attempt == state.hud.seq
		if rec.actor ~= me or age < 0 or age >= (same and 2.5 or 0.65) then
			sent[it] = nil
		elseif Ability.GetCooldown and (Ability.GetCooldown(it) or 0) > 0 then
			rec.cooldown = true
			return false
		elseif rec.cooldown then
			sent[it] = nil
		else
			return false
		end
	end
	if Ability.GetCooldown and (Ability.GetCooldown(it) or 0) > 0 then return false end
	if type(Ability.CanBeExecuted) == "function" and Ability.CanBeExecuted(it) ~= -1 then
		return false
	end
	if type(Ability.IsCastable) == "function" and not Ability.IsCastable(it, mana or 0) then
		return false
	end
	if need_charges and H.get_item_charges(it) <= 0 then
		return false
	end
	local name = Ability.GetName(it)
	if (name == "item_black_king_bar" or name == "item_minotaur_horn") and immunity_blocked(me, name, sent) then return false end
	if state.frame_in_update and not (urgent_stun and name == "item_abyssal_blade") and not H.item_leaves_combo_mana(me, it, mana or 0) then return false end
	return true
end

function H.get_item_enemy_range(me, it, name)
	local bonus = H.get_cast_bonus(me)
	if name == "item_force_staff" then
		return H.ab_val(it, "enemy_cast_range", 850) + bonus
	end
	if name == "item_hurricane_pike" then
		return H.ab_val(it, "cast_range_enemy", 425) + bonus
	end
	if name == "item_harpoon" then
		return H.ab_val(it, "cast_range_enemy", 700) + bonus
	end
	local cr = (it and Ability and type(Ability.GetCastRange) == "function") and Ability.GetCastRange(it) or 0
	if type(cr) ~= "number" then
		cr = 0
	end
	if type(name) == "string" and name:find("item_dagon", 1, true) == 1 then
		if cr <= 0 or cr == 640 then
			cr = 640 + H.ab_val(it, "cast_range_bonus", 60)
		end
		return cr + bonus
	end
	if cr <= 0 then
		local fb = 600
		if name == "item_sheepstick" or name == "item_ethereal_blade" then
			fb = 800
		elseif name == "item_orchid" or name == "item_bloodthorn" or name == "item_nullifier" or name == "item_blood_grenade" then
			fb = 900
		elseif name == "item_rod_of_atos" or name == "item_gungir" then
			fb = 1100
		elseif name == "item_spirit_vessel" or name == "item_urn_of_shadows" then
			fb = 750
		elseif name == "item_essence_distiller" then
			fb = 850
		elseif name == "item_heavens_halberd" or name == "item_skypiercer" then
			fb = 500
		elseif name == "item_cyclone" or name == "item_wind_waker" then
			fb = 550
		elseif name == "item_starforge" or name == "item_meteor_hammer" or name == "item_diffusal_blade" or name == "item_disperser" or name == "item_brick" then
			fb = 600
		elseif name == "item_abyssal_blade" then
			fb = 175
		elseif name == "item_crippling_crossbow" or name == "item_heavy_blade" then
			fb = 700
		elseif name == "item_psychic_headband" then
			fb = 650
		elseif name == "item_fallen_sky" then
			fb = 1200
		end
		cr = fb
	end
	return cr + bonus
end

function H.get_blink_range(me, it)
	local br = H.ab_val(it, "blink_range", 1200)
	return br + H.get_cast_bonus(me)
end

function H.is_linkens_protected(target)
	if not target or not Entity or not Entity.IsEntity(target) then
		return false
	end
	if NPC and type(NPC.IsLinkensProtected) == "function" and NPC.IsLinkensProtected(target) == true then
		return true
	end
	if NPC and type(NPC.HasModifier) == "function" and NPC.HasModifier(target, "modifier_item_sphere_target") == true then
		return true
	end
	if state.orders.pop then state.orders.pop[target] = nil end
	return false
end

function H.is_spell_reflect_active(target)
	if not target or not Entity or not Entity.IsEntity(target) then
		return false
	end
	if NPC and type(NPC.HasModifier) == "function" then
		for name in pairs(K.REFLECT_MODS) do
			if NPC.HasModifier(target, name) == true then
				return true
			end
		end
	end
	if NPC and type(NPC.GetModifierProperty) == "function" and Enum and Enum.ModifierFunction and Enum.ModifierFunction.MODIFIER_PROPERTY_REFLECT_SPELL ~= nil then
		local v = NPC.GetModifierProperty(target, Enum.ModifierFunction.MODIFIER_PROPERTY_REFLECT_SPELL)
		if type(v) == "number" and v > 0 then
			return true
		end
	end
	return false
end

function H.is_target_in_ally_cc(target)
	if not target or not NPC or type(NPC.HasModifier) ~= "function" then
		return false
	end
	for name in pairs(K.ALLY_PRIORITY_CC_MODS) do
		if NPC.HasModifier(target, name) == true then
			return true
		end
	end
	return false
end

function H.has_purgeable_buff(target, my_team, now)
	if not target or not NPC then
		return false
	end
	local ts = tonumber(now) or 0
	if type(NPC.GetModifiers) == "function" and Modifier and type(Modifier.GetName) == "function" then
		local mods = NPC.GetModifiers(target)
		if type(mods) == "table" then
			for i = 1, #mods do
				local mod = mods[i]
				if mod then
					local name = Modifier.GetName(mod) or ""
					if K.PURGEABLE_ENEMY_BUFFS[name] then
						local die = (type(Modifier.GetDieTime) == "function") and Modifier.GetDieTime(mod) or 0
						local alive = (type(die) ~= "number" or die <= 0 or die > ts)
						if alive then
							if name == "modifier_item_ethereal_blade_ethereal" or name == "modifier_pugna_decrepify" then
								if my_team ~= nil and type(Modifier.GetTeam) == "function" and Modifier.GetTeam(mod) ~= my_team then
									return true
								end
							else
								return true
							end
						end
					end
				end
			end
			return false
		end
	end
	if type(NPC.HasModifier) == "function" then
		for name in pairs(K.PURGEABLE_ENEMY_BUFFS) do
			if name ~= "modifier_item_ethereal_blade_ethereal" and name ~= "modifier_pugna_decrepify" then
				if NPC.HasModifier(target, name) == true then
					return true
				end
			end
		end
	end
	return false
end

function H.has_scepter(me)
	if not me then
		return false
	end
	if NPC and type(NPC.HasScepter) == "function" and NPC.HasScepter(me) == true then
		return true
	end
	if NPC and type(NPC.HasModifier) == "function" and NPC.HasModifier(me, "modifier_item_ultimate_scepter") == true then
		return true
	end
	if NPC and type(NPC.HasModifier) == "function" and NPC.HasModifier(me, "modifier_item_ultimate_scepter_consumed") == true then
		return true
	end
	if NPC and type(NPC.HasScepter) == "function" and NPC.HasScepter(me) == false then return false end
	local f = state.ab.f
	if f and Ability and type(Ability.IsHidden) == "function" and not Ability.IsHidden(f) then
		return true
	end
	return false
end

function H.has_state_safe(npc, state_key)
	if not npc or not NPC or type(NPC.HasState) ~= "function" then
		return false
	end
	local ms = Enum and Enum.ModifierState
	local sv = ms and ms[state_key] or nil
	if sv == nil then
		return false
	end
	return NPC.HasState(npc, sv) == true
end

function H.is_muted(me)
	return H.has_state_safe(me, "MODIFIER_STATE_MUTED")
end

function H.is_silenced(me)
	if NPC and type(NPC.IsSilenced) == "function" and NPC.IsSilenced(me) == true then
		return true
	end
	return H.has_state_safe(me, "MODIFIER_STATE_SILENCED")
end

function H.is_rooted(me)
	return H.has_state_safe(me, "MODIFIER_STATE_ROOTED")
end

function H.is_disarmed(me)
	return H.has_state_safe(me, "MODIFIER_STATE_DISARMED")
end

function H.is_stunned_or_hexed(me)
	if NPC and type(NPC.IsStunned) == "function" and NPC.IsStunned(me) == true then
		return true
	end
	return H.has_state_safe(me, "MODIFIER_STATE_STUNNED") or H.has_state_safe(me, "MODIFIER_STATE_HEXED")
end

function H.is_self_channelling(npc)
	if not npc then
		return false
	end
	if NPC and type(NPC.GetChannellingAbility) == "function" then
		local cab = NPC.GetChannellingAbility(npc)
		if cab ~= nil then
			if Ability and type(Ability.IsChannelling) == "function" then
				if Ability.IsChannelling(cab) == true then
					return true
				end
			else
				return true
			end
		end
	end
	if NPC and type(NPC.GetItem) == "function" and Ability and type(Ability.IsChannelling) == "function" then
		local items = K.SELF_CHANNEL_ITEMS
		for i = 1, #items do
			local it = NPC.GetItem(npc, items[i], true)
			if it and Ability.IsChannelling(it) == true then
				return true
			end
		end
	end
	if NPC and type(NPC.HasModifier) == "function" and NPC.HasModifier(npc, K.MOD_TP) == true then
		return true
	end
	if NPC and type(NPC.IsChannellingAbility) == "function" and NPC.IsChannellingAbility(npc) == true then
		return true
	end
	return false
end

function H.order_attack_target(me, target)
	if not me or not target then
		return false
	end
	return H.issue_order(me, Enum.UnitOrder.DOTA_UNIT_ORDER_ATTACK_TARGET, target, nil, nil, false, true)
end

function H.order_move_pos(me, x, y, z)
	if not me or x == nil or y == nil then
		return false
	end
	return H.issue_order(me, Enum.UnitOrder.DOTA_UNIT_ORDER_MOVE_TO_POSITION, nil, Vector(x, y, z or 0), nil, false, true)
end

function H.can_cast_blood_grenade(me, it)
	if not me or not it or not Entity or type(Entity.GetHealth) ~= "function" then
		return false
	end
	local hp = Entity.GetHealth(me) or 0
	local charges = H.get_item_charges(it)
	local loss = 75 + ((charges <= 1) and 50 or 0)
	return (hp - loss) >= (cfg.grenade_hp or 250)
end

function H.get_hp_pct(npc)
	if not npc or not Entity or type(Entity.GetHealth) ~= "function" or type(Entity.GetMaxHealth) ~= "function" then
		return 1.0
	end
	local mx = Entity.GetMaxHealth(npc)
	if type(mx) ~= "number" or mx <= 0 then
		return 1.0
	end
	return (Entity.GetHealth(npc) or 0) / mx
end

function H.pending_pop(me, target, now)
	local pending = state.orders.pop
	local p = pending and pending[target]
	if not p then return false end
	if p.owner ~= me or now < p.at or now >= p.expiry or not Entity.IsEntity(target)
		or not Entity.IsAlive(target) or Entity.IsDormant(target) then
		pending[target] = nil
		return false
	end
	local mod = NPC.GetModifier and NPC.GetModifier(target, "modifier_item_sphere_target")
	if p.mod ~= mod then
		pending[target] = nil
		return false
	end
	return true
end

function H.remember_pop(me, target, it, name, now, dist)
	local speed = H.ab_val(it, "projectile_speed", 0)
	local flight = speed > 0 and dist / speed or 0
	if speed <= 0 and name == "item_rod_of_atos" then flight = 0.65 end
	local pending = state.orders.pop
	if not pending then pending = {}; state.orders.pop = pending end
	pending[target] = {
		owner = me, item = it, at = now, expiry = now + math.min(1.6, flight + 0.16 + H.get_ping()),
		mod = NPC.GetModifier and NPC.GetModifier(target, "modifier_item_sphere_target"),
	}
end

function H.try_pop_linken(me, target, now, mana)
	if not cfg.items_enable or not cfg.linken_enable or H.is_muted(me) then
		return false
	end
	if not H.is_linkens_protected(target) then
		return false
	end
	if H.pending_pop(me, target, now) or not Entity.IsAlive(target) or Entity.IsDormant(target) then return false end
	local mx, my = H.get_xyz(me)
	local tx, ty = H.get_xyz(target)
	if not mx or not tx then
		return false
	end
	local dist = H.dist2d_xy(mx, my, tx, ty)
	local hull = H.get_hull(target)
	local reflect = cfg.reflect_safe and H.is_spell_reflect_active(target)
	local cc = H.get_unit_cc_rem(target, now)
	if cc.is_invuln or cc.is_bkb then return false end
	local avoid = H.avoid_return(me, target)
	local order = H.get_linken_order()
	for i = 1, #order do
		local id = order[i]
		local skip_reflect = reflect and K.REFLECT_SKIP_POP_IDS[id] == true
		local damage = id == "item_dagon" or id == "item_ethereal_blade" or id == "item_orchid" or id == "item_bloodthorn"
			or id == "item_cyclone" or id == "item_wind_waker"
		if not skip_reflect and not (avoid and damage) then
			local it, nm = H.find_hero_item(me, id)
			if H.is_item_ready(me, it, mana, false) then
				local rng = H.get_item_enemy_range(me, it, nm)
				if dist <= (rng + hull - 10) then
					if H.order_cast_target(me, it, target, false) then
						H.remember_pop(me, target, it, nm or id, now, dist)
						H.trace(nm or id, NPC.GetUnitName(target), "CAST", "linken_pop", now)
						return true
					end
				end
			end
		end
	end
	return false
end

local function can_threaten(enemy, now)
	local cc = H.get_unit_cc_rem(enemy, now)
	return not cc.is_invuln and cc.hard_cc_rem <= 0.45
end

local function primary_threat(me, target, now, action, hp)
	if H.is_silenced(me) or H.is_rooted(me) then return true end
	if not can_threaten(target, now) then return false end
	if action == "escape" or state.active_mode ~= "COMBO" or hp < 0.45 then return true end
	if action ~= "kick_guard" and not H.fight_context(me, target, now).reason
		and H.kick_budget(me, target, NPC.GetMana(me) or 0, now) == 0 then return true end
	if H.is_self_channelling(target) then return true end
	if NPC.GetAbilityByIndex then
		for i = 0, 5 do
			local ab = NPC.GetAbilityByIndex(target, i)
			if ab and H.is_ab_in_phase(ab) then return true end
		end
	end
	return false
end

local function immunity_distance(me, target, dist, mx, my, now, action, hp)
	local nearest, range = math.huge, math.max(550, cfg.bkb_distance)
	if dist <= range and primary_threat(me, target, now, action, hp) then
		if dist <= math.min(550, cfg.bkb_distance) then return dist end
		nearest = dist
	end
	local team, heroes = Entity.GetTeamNum(me), H.heroes()
	for i = 1, #heroes do
		local enemy = heroes[i]
		if enemy ~= target and H.is_valid_enemy_hero(enemy, team) then
			local x, y = H.get_xyz(enemy)
			local d = x and H.dist2d_xy(mx, my, x, y)
			if d and d <= range and d < nearest and can_threaten(enemy, now) then nearest = d end
		end
	end
	return nearest
end

local function bloodstone_window(me, target, dist, now, hp, w_windup)
	local ts = H.ab_val(state.ab.r, "damage_interval", 1) + H.get_ping()
	local team, heroes = Entity.GetTeamNum(me), H.heroes()
	for i = 1, #heroes do
		local enemy = heroes[i]
		if H.is_valid_enemy_hero(enemy, team) and (H.get_mag_rem(enemy, now, true) or 0) >= ts
			and not H.get_unit_cc_rem(enemy, now).is_invuln then return "magnetize" end
	end
	if hp >= 0.78 or dist > 650 or H.avoid_return(me, target) then return end
	local cc = H.get_unit_cc_rem(target, now)
	if cc.is_invuln or cc.is_bkb then return end
	local roll = state.roll
	if w_windup and roll.watching and roll.target == target and not roll.aborted then return "roll" end
	local c = state.combo.chain
	if c and c.target == target and c.moved and c.ent and c.at <= now and c.end_at > now then
		local tx, ty = H.get_xyz(target)
		local sx, sy = H.get_xyz(c.ent)
		if sx and tx and Entity.IsAlive(c.ent) and (tx - sx) * c.dx + (ty - sy) * c.dy > 0
			and math.abs((tx - sx) * c.dy - (ty - sy) * c.dx) <= 180 then return "stone" end
	end
end

function H.in_reapplying_silence(me)
	if not me or not NPC or type(NPC.HasModifier) ~= "function" then return false end
	return NPC.HasModifier(me, "modifier_riki_smoke_screen") == true
		or NPC.HasModifier(me, "modifier_disruptor_static_storm") == true
		or NPC.HasModifier(me, "modifier_night_stalker_crippling_fear") == true
end

function H.in_reapplying_root(me)
	if not me or not NPC or type(NPC.HasModifier) ~= "function" then return false end
	return NPC.HasModifier(me, "modifier_abyssal_underlord_pit_of_malice_ensare") == true
end

function H.count_nearby_allies(me, mx, my, radius, max_hp_pct, exclude_mod)
	if not me or not mx or not my or not radius then return 0 end
	local count = 0
	if Entity.IsAlive(me)
		and (not max_hp_pct or H.get_hp_pct(me) <= max_hp_pct)
		and (not exclude_mod or not NPC.HasModifier(me, exclude_mod)) then
		count = 1
	end
	local team = Entity.GetTeamNum(me)
	local heroes = H.heroes()
	for i = 1, #heroes do
		local a = heroes[i]
		if a ~= me and a and Entity.IsEntity(a) and Entity.IsHero(a) and Entity.IsAlive(a)
			and (not Entity.IsDormant(a)) and Entity.GetTeamNum(a) == team
			and (not NPC.IsIllusion(a)) and (not H.has_state_safe(a, "MODIFIER_STATE_OUT_OF_GAME"))
			and (not exclude_mod or not NPC.HasModifier(a, exclude_mod)) then
			local ax, ay = H.get_xyz(a)
			if ax and H.dist2d_xy(mx, my, ax, ay) <= radius then
				if not max_hp_pct or H.get_hp_pct(a) <= max_hp_pct then
					count = count + 1
				end
			end
		end
	end
	return count
end

local function has_bm_threat(me, target, mx, my, now, radius)
	local team = Entity.GetTeamNum(me)
	if target and H.is_valid_enemy_hero(target, team) then
		local tx, ty = H.get_xyz(target)
		if tx and H.dist2d_xy(mx, my, tx, ty) <= radius and not H.get_unit_cc_rem(target, now).is_invuln then
			return true
		end
	end
	local heroes = H.heroes()
	for i = 1, #heroes do
		local e = heroes[i]
		if e ~= target and H.is_valid_enemy_hero(e, team) then
			local x, y = H.get_xyz(e)
			if x and H.dist2d_xy(mx, my, x, y) <= radius and not H.get_unit_cc_rem(e, now).is_invuln then
				return true
			end
		end
	end
	return false
end

local function has_item_victim(me, target, mx, my, now, radius, damaging, debuff)
	local cc = H.get_unit_cc_rem(target, now)
	local tx, ty = H.get_xyz(target)
	local t_in = tx and H.dist2d_xy(mx, my, tx, ty) <= radius
	if state.active_mode == "COMBO" and not t_in then return false, 0 end
	local t_useful = t_in and not cc.is_bkb and not cc.is_invuln and (not debuff or not NPC.HasModifier(target, debuff))
	if damaging and t_in and H.avoid_return(me, target) then return false, 0 end
	local count = t_useful and 1 or 0
	if t_useful and not damaging then return true, count end
	local heroes, team = H.heroes(), Entity.GetTeamNum(me)
	for i = 1, #heroes do
		local e = heroes[i]
		if e ~= target and H.is_valid_enemy_hero(e, team) then
			local x, y = H.get_xyz(e)
			if x and H.dist2d_xy(mx, my, x, y) <= radius then
				local other = H.get_unit_cc_rem(e, now)
				if not other.is_invuln then
					if damaging and H.avoid_return(me, e) then return false, 0 end
					if not other.is_bkb and (not debuff or not NPC.HasModifier(e, debuff)) then
						count = count + 1
					end
				end
			end
		end
	end
	return count > 0, count
end

function H.try_use_immediate_buffs(me, target, dist, now, mana, only_ignore_channel, in_w_windup, urgent_only, action, kick_mana)
	if not cfg.items_enable or not target or H.is_muted(me) then
		return false
	end
	local mx, my, mz = H.get_xyz(me)
	if not mx then
		return false
	end
	local w_windup = (in_w_windup == true) or state.roll.watching
	local tname = (target and NPC.GetUnitName(target)) or "target"
	local function cast_nt(it, nm, why)
		if kick_mana and mana - H.ability_mana(it, 0) < kick_mana and H.get_hp_pct(me) >= 0.30 then
			H.trace(nm, tname, "SKIP", "kick_mana", now)
			return false
		end
		if H.order_cast_no_target(me, it, now, false) then
			H.trace(nm, tname, "CAST", why, now)
			return true
		end
		return false
	end
	local hp_pct = H.get_hp_pct(me)
	if not only_ignore_channel and not (w_windup and (state.roll.moving or H.is_rolling(me))) then
		local bkb = H.is_combo_item_enabled("item_black_king_bar") and H.find_hero_item(me, "item_black_king_bar") or nil
		local horn = cfg.neutrals_enable and H.is_neutral_enabled("item_minotaur_horn") and H.find_hero_item(me, "item_minotaur_horn") or nil
		local bkb_ready = bkb and H.is_item_ready(me, bkb, mana, false)
		local horn_ready = horn and H.is_item_ready(me, horn, mana, false)
		if bkb_ready or horn_ready then
			local near = immunity_distance(me, target, dist, mx, my, now, action, hp_pct)
			if near <= cfg.bkb_distance and bkb_ready and cast_nt(bkb, "item_black_king_bar", "immune") then return true end
			if near <= 550 and horn_ready and cast_nt(horn, "item_minotaur_horn", "neutral_bkb") then return true end
		end
		local bs = hp_pct < cfg.bloodstone_hp and H.is_combo_item_enabled("item_bloodstone") and H.find_hero_item(me, "item_bloodstone") or nil
		if bs and H.is_item_ready(me, bs, mana, false) then
			local why = bloodstone_window(me, target, dist, now, hp_pct, w_windup)
			if why and cast_nt(bs, "item_bloodstone", why) then return true end
		end
	end
	if action == "kick_guard" then return false end
	local veil = H.is_combo_item_enabled("item_veil_of_discord") and H.find_hero_item(me, "item_veil_of_discord") or nil
	if action ~= "escape" and veil and dist <= 880 and H.is_item_ready(me, veil, mana, false) then
		local vmod = K.ITEM_DEBUFF_MODS.item_veil_of_discord
		if has_item_victim(me, target, mx, my, now, H.ab_val(veil, "debuff_radius", 900), false, vmod) then
			if cast_nt(veil, "item_veil_of_discord", "amp") then
				return true
			end
		end
	end
	local shiva = H.is_combo_item_enabled("item_shivas_guard") and H.find_hero_item(me, "item_shivas_guard") or nil
	if shiva and H.is_item_ready(me, shiva, mana, false) then
		local shiva_ok, shiva_cnt = has_item_victim(me, target, mx, my, now, H.ab_val(shiva, "blast_radius", 840), true)
		if shiva_ok and shiva_cnt >= (cfg.team_shivas or 1) and cast_nt(shiva, "item_shivas_guard", "aoe_slow") then
			return true
		end
	end
	local bm = H.is_combo_item_enabled("item_blade_mail") and H.find_hero_item(me, "item_blade_mail") or nil
	if bm and hp_pct <= (cfg.blade_mail_hp or 1.0) and H.is_item_ready(me, bm, mana, false) then
		if has_bm_threat(me, target, mx, my, now, 650) and cast_nt(bm, "item_blade_mail", "reflect") then
			return true
		end
	end
	if only_ignore_channel then
		return false
	end
	if urgent_only then
		return false
	end
	local my_team = Entity.GetTeamNum(me)
	local fx, fy = H.get_fountain_pos(my_team)
	local on_fountain = H.is_on_own_fountain(me, my_team, fx, fy)
	local pipe = H.is_combo_item_enabled("item_pipe") and H.find_hero_item(me, "item_pipe") or nil
	if pipe and dist <= 800 and H.is_item_ready(me, pipe, mana, false)
		and H.count_nearby_allies(me, mx, my, H.ab_val(pipe, "aura_radius", 1200)) >= (cfg.team_pipe or 1) then
		if cast_nt(pipe, "item_pipe", "barrier") then
			return true
		end
	end
	local crim = H.is_combo_item_enabled("item_crimson_guard") and H.find_hero_item(me, "item_crimson_guard") or nil
	if crim and dist <= 800 and H.is_item_ready(me, crim, mana, false)
		and H.count_nearby_allies(me, mx, my, H.ab_val(crim, "bonus_aoe_radius", 1200)) >= (cfg.team_crimson or 1) then
		if cast_nt(crim, "item_crimson_guard", "barrier") then
			return true
		end
	end
	local grv = (not on_fountain) and dist <= 900 and H.is_combo_item_enabled("item_guardian_greaves") and H.find_hero_item(me, "item_guardian_greaves") or nil
	if grv and H.is_item_ready(me, grv, mana, false) then
		local grv_dispel = (H.is_silenced(me) and not H.in_reapplying_silence(me)) or (H.is_rooted(me) and not H.in_reapplying_root(me))
		local grv_heal = (not NPC.HasModifier(me, "modifier_item_mekansm_noheal"))
			and (hp_pct <= 0.55 or H.count_nearby_allies(me, mx, my, H.ab_val(grv, "aura_radius", 1200), 0.75, "modifier_item_mekansm_noheal") >= (cfg.team_greaves or 2))
		if (grv_dispel or grv_heal) and cast_nt(grv, "item_guardian_greaves", grv_dispel and "self_dispel" or "team_heal") then
			return true
		end
	end
	local mek = (not on_fountain) and dist <= 900 and H.is_combo_item_enabled("item_mekansm") and H.find_hero_item(me, "item_mekansm") or nil
	if mek and (not NPC.HasModifier(me, "modifier_item_mekansm_noheal")) and H.is_item_ready(me, mek, mana, false)
		and (hp_pct <= 0.55 or H.count_nearby_allies(me, mx, my, H.ab_val(mek, "heal_radius", 1200), 0.75, "modifier_item_mekansm_noheal") >= (cfg.team_greaves or 2)) then
		if cast_nt(mek, "item_mekansm", "team_heal") then
			return true
		end
	end
	local brg = action ~= "escape" and H.is_combo_item_enabled("item_boots_of_bearing") and H.find_hero_item(me, "item_boots_of_bearing") or nil
	if brg and dist <= 900 and H.is_item_ready(me, brg, mana, false)
		and H.count_nearby_allies(me, mx, my, H.ab_val(brg, "radius", 1200)) >= (cfg.team_bearing or 2) then
		if cast_nt(brg, "item_boots_of_bearing", "team_haste") then
			return true
		end
	end
	if cfg.neutrals_enable then
		local ash = H.is_neutral_enabled("item_ash_legion_shield") and H.find_hero_item(me, "item_ash_legion_shield") or nil
		if ash and dist <= 600 and H.is_item_ready(me, ash, mana, false) then
			if cast_nt(ash, "item_ash_legion_shield", "neutral_shield") then
				return true
			end
		end
		local cup = H.is_neutral_enabled("item_kobold_cup") and H.find_hero_item(me, "item_kobold_cup") or nil
		if cup and dist <= 1100 and H.is_item_ready(me, cup, mana, false) then
			if cast_nt(cup, "item_kobold_cup", "neutral_ms") then
				return true
			end
		end
		local jidi = H.is_neutral_enabled("item_jidi_pollen_bag") and H.find_hero_item(me, "item_jidi_pollen_bag") or nil
		if jidi and dist <= 860 and H.is_item_ready(me, jidi, mana, false) then
			if has_item_victim(me, target, mx, my, now, H.ab_val(jidi, "debuff_radius", 900), true, K.ITEM_DEBUFF_MODS.item_jidi_pollen_bag) then
				if cast_nt(jidi, "item_jidi_pollen_bag", "neutral_poison") then
					return true
				end
			end
		end
		local dem = H.is_neutral_enabled("item_demonicon") and H.find_hero_item(me, "item_demonicon") or nil
		if dem and dist <= 750 and H.is_item_ready(me, dem, mana, false) then
			if cast_nt(dem, "item_demonicon", "neutral_summon") then
				return true
			end
		end
		local prism = H.is_neutral_enabled("item_riftshadow_prism") and H.find_hero_item(me, "item_riftshadow_prism") or nil
		if prism and dist <= 750 and hp_pct > 0.45 and H.is_item_ready(me, prism, mana, false) then
			if cast_nt(prism, "item_riftshadow_prism", "neutral_illu") then
				return true
			end
		end
	end
	if w_windup then
		return false
	end
	local lotus = H.is_combo_item_enabled("item_lotus_orb") and H.find_hero_item(me, "item_lotus_orb") or nil
	if lotus and dist <= 750 and (not NPC.HasModifier(me, "modifier_item_lotus_orb_active")) and H.is_item_ready(me, lotus, mana, false) then
		if H.order_cast_target(me, lotus, me, false) then
			H.trace("item_lotus_orb", tname, "CAST", "self_lotus", now)
			return true
		end
	end
	if not cfg.neutrals_enable then
		return false
	end
	local idol = H.is_neutral_enabled("item_idol_of_screeauk") and H.find_hero_item(me, "item_idol_of_screeauk") or nil
	if idol and dist <= 650 and H.is_item_ready(me, idol, mana, false) then
		if cast_nt(idol, "item_idol_of_screeauk", "neutral_evasion") then
			return true
		end
	end
	local mand = H.is_neutral_enabled("item_metamorphic_mandible") and H.find_hero_item(me, "item_metamorphic_mandible") or nil
	if mand and dist >= 320 and dist <= 1100 and H.is_item_ready(me, mand, mana, false) then
		if cast_nt(mand, "item_metamorphic_mandible", "neutral_chase") then
			return true
		end
	end
	local max_mp = (NPC and type(NPC.GetMaxMana) == "function") and (NPC.GetMaxMana(me) or 0) or 0
	local mp_pct = (max_mp > 0) and (mana / max_mp) or 1.0
	local md = H.is_neutral_enabled("item_mana_draught") and H.find_hero_item(me, "item_mana_draught") or nil
	if md and mp_pct < 0.65 and dist > 550 and H.is_item_ready(me, md, mana, false) then
		if cast_nt(md, "item_mana_draught", "neutral_mana") then
			return true
		end
	end
	local flk = H.is_neutral_enabled("item_flicker") and H.find_hero_item(me, "item_flicker") or nil
	if flk and not H.is_rooted(me) and (hp_pct < 0.42 or H.is_silenced(me)) and H.is_item_ready(me, flk, mana, false) then
		if cast_nt(flk, "item_flicker", "neutral_dispel") then
			return true
		end
	end
	local pc = H.is_neutral_enabled("item_polliwog_charm") and H.find_hero_item(me, "item_polliwog_charm") or nil
	if pc and hp_pct < 0.72 and H.is_item_ready(me, pc, mana, false) then
		if H.order_cast_target(me, pc, me, false) then
			H.trace("item_polliwog_charm", tname, "CAST", "neutral_heal", now)
			return true
		end
	end
	local seeds = H.is_neutral_enabled("item_seeds_of_serenity") and H.find_hero_item(me, "item_seeds_of_serenity") or nil
	if seeds and hp_pct < 0.72 and dist <= 500 and H.is_item_ready(me, seeds, mana, false) then
		if H.order_cast_pos(me, seeds, mx, my, mz, false) then
			H.trace("item_seeds_of_serenity", tname, "CAST", "neutral_heal", now)
			return true
		end
	end
	return false
end

function H.is_on_own_fountain(u, my_team, fx, fy)
	if not u or not NPC or type(NPC.HasModifier) ~= "function" then
		return false
	end
	if NPC.HasModifier(u, "modifier_fountain_aura_buff") ~= true then
		return false
	end
	local ux, uy = H.get_xyz(u)
	if not ux or not fx then
		return false
	end
	return H.dist2d_xy(ux, uy, fx, fy) <= 1200
end

function H.try_use_distiller_ally_heal(me, now, mana, max_pct_override)
	if not cfg.items_enable or not cfg.distiller_ally or H.is_muted(me) then
		return false
	end
	if not urn_ready(me, now) then return false end
	local it = H.find_hero_item(me, "item_essence_distiller")
	if not H.is_item_ready(me, it, mana, true) then
		return false
	end
	local mx, my = H.get_xyz(me)
	if not mx then
		return false
	end
	local rng = H.get_item_enemy_range(me, it, "item_essence_distiller")
	local my_team = Entity.GetTeamNum(me)
	local fx, fy = H.get_fountain_pos(my_team)
	local best_ally, best_pct = nil, max_pct_override or (cfg.distiller_pct or 45) * 0.01
	local my_pct = H.get_hp_pct(me)
	if my_pct < math.min(0.35, best_pct) and (not NPC.HasModifier(me, "modifier_item_essence_distiller_heal")) and (not H.is_on_own_fountain(me, my_team, fx, fy)) then
		best_ally = me
		best_pct = my_pct
	end
	local heroes = H.heroes()
	for i = 1, #heroes do
		local a = heroes[i]
		if a ~= me and a and Entity.IsEntity(a) and Entity.IsHero(a) and Entity.IsAlive(a) and (not Entity.IsDormant(a)) and Entity.GetTeamNum(a) == my_team and (not NPC.IsIllusion(a)) then
			local ax, ay = H.get_xyz(a)
			if ax and H.dist2d_xy(mx, my, ax, ay) <= (rng + H.get_hull(a)) then
				local pct = H.get_hp_pct(a)
				if pct < best_pct and (not NPC.HasModifier(a, "modifier_item_essence_distiller_heal")) and (not H.is_on_own_fountain(a, my_team, fx, fy)) then
					local acc = H.get_unit_cc_rem(a, now)
					if not acc.is_invuln then
						best_ally = a
						best_pct = pct
					end
				end
			end
		end
	end
	if best_ally and H.order_cast_target(me, it, best_ally, false) then
		state.orders.urn_until = now + 0.16 + H.get_ping()
		H.trace("item_essence_distiller", NPC.GetUnitName(best_ally), "CAST", "ally_heal", now)
		return true
	end
	return false
end

function H.grenade_point(me, target, it, mx, my, tx, ty, ping, now)
	local speed = H.ab_val(it, "speed", 1100)
	local aoe = H.ab_val(it, "radius", 300)
	local range = math.max(0, H.get_item_enemy_range(me, it, "item_blood_grenade") - 15)
	local cp = Ability.GetCastPoint and Ability.GetCastPoint(it) or 0
	local start = (cp > 0 and cp or 0.2) + ping
	local px, py = tx, ty
	local x, y = px, py
	for i = 1, 4 do
		local dx, dy, d = H.unit_dir(px - mx, py - my)
		local limited = math.min(d, range)
		x, y = mx + dx * limited, my + dy * limited
		px, py = H.predict_pos(target, start + limited / speed, now)
		if not px then return nil end
	end
	if H.dist2d_xy(px, py, x, y) <= aoe - 12 then return x, y, start end
	return nil
end

function H.await_ethereal(me, target, now)
	local p = state.orders.ethereal
	if not p then return false end
	if p.owner ~= me or p.target ~= target or now < p.at or now >= p.expiry
		or NPC.HasModifier(target, K.ITEM_DEBUFF_MODS.item_ethereal_blade)
		or H.is_spell_reflect_active(target) or H.is_linkens_protected(target) then
		state.orders.ethereal = nil
		return false
	end
	return true
end

function H.dagon_lethal(target, it, name)
	if not it or type(name) ~= "string" or not Entity.GetHealth or not NPC.GetMagicalArmorDamageMultiplier then return false end
	local mult = NPC.GetMagicalArmorDamageMultiplier(target)
	local hp = Entity.GetHealth(target)
	local level = tonumber(name:match("_(%d+)$")) or 1
	local damage = H.ab_val(it, "damage", 300 + 100 * level)
	return mult and hp and hp > 0 and damage * mult >= hp
end

local function area_return_risk(me, target, x, y, radius)
	local heroes, team = H.heroes(), Entity.GetTeamNum(me)
	for i = 1, #heroes do
		local e = heroes[i]
		if e ~= target and H.is_valid_enemy_hero(e, team) and H.avoid_return(me, e) then
			local ex, ey = H.get_xyz(e)
			if ex and H.dist2d_xy(x, y, ex, ey) <= radius then return true end
		end
	end
	return false
end

local function item_damage_radius(it, name)
	if name == "item_heavy_blade" or name == "item_blood_grenade" then return H.ab_val(it, "radius", 300) end
	if name == "item_starforge" or name == "item_meteor_hammer" then return H.ab_val(it, "impact_radius", 400) end
	if name == "item_fallen_sky" then return H.ab_val(it, "impact_radius", 315) end
end

function H.abyssal_candidate(me, target, cc, dist, now, mana, interrupt)
	if not cfg.items_enable or not H.is_combo_item_enabled("item_abyssal_blade") or cc.is_invuln or cc.hard_unknown
		or cc.hard_cc_rem > math.min(0.15, H.get_ping() + 0.035) or H.pending_control(target, now) then return end
	local blade = H.find_hero_item(me, "item_abyssal_blade")
	if not blade or not Entity.IsAbility(blade) or H.is_muted(me) or H.is_ab_in_phase(blade)
		or mana < H.ability_mana(blade, 75) or H.is_petrified(target) or H.target_in_zone(target)
		or (cfg.reflect_safe and H.is_spell_reflect_active(target)) then return end
	local range = H.get_item_enemy_range(me, blade, "item_abyssal_blade") + H.get_hull(target) - 10
	if dist > range then return end
	local immune = cc.is_bkb or H.is_debuff_immune(target)
	if immune and Ability.GetImmunityType and Enum.ImmunityTypes then
		local check = Ability.GetImmunityType(blade, true)
		local types = Enum.ImmunityTypes
		if check and (check == types.SPELL_IMMUNITY_ENEMIES_NO or check == types.SPELL_IMMUNITY_ALLIES_YES_ENEMIES_NO) then return end
	end
	local channel = interrupt
	if not channel and cfg.auto_interrupt and (state.active_mode ~= "COMBO" or cfg.combat_interrupt) then
		local name, item, rem = H.get_enemy_channel_info(target, now, false)
		if name and (not item or cfg.play_style ~= 2) then
			if rem and rem < H.get_ping() + (Ability.GetCastPoint and Ability.GetCastPoint(blade, true) or 0) + 0.05 then return end
			channel = true
		end
	end
	if not H.is_item_ready(me, blade, mana, false, channel) then return end
	if channel then return blade, "interrupt" end
	if immune then return blade, "immune" end
	if cc.hard_cc_rem > 0 then return blade, "chain" end
	if NPC.IsRunning and NPC.IsRunning(target) and not cc.is_immobile then
		local mx, my = H.get_xyz(me)
		local px, py = H.predict_pos(target, H.get_ping() + 0.14, now)
		if mx and px and H.dist2d_xy(mx, my, px, py) > math.max(dist + 10, range - 35) then return blade, "chase" end
	end
	if cfg.play_style == 2 then return end
	if cfg.play_style == 1 and not H.is_silenced(me) and not H.is_rooted(me)
		and H.is_ab_enabled(K.AB_W) and H.is_ability_ready(state.ab.w, mana) then return end
	return blade, "stun"
end

function H.pull_in_flight(me, target, now)
	local p = state.combo.pull
	if not p then return false end
	if p.me ~= me or now < p.at or now >= p.until_at then state.combo.pull = nil return false end
	return target == p.target
end

function H.try_use_offensive_items(me, target, cc, dist, now, mana, burst_mode, insec_dir_x, insec_dir_y, instant_only, roll_blocked)
	if not cfg.items_enable or H.is_muted(me) or not target or cc.is_invuln then
		return false
	end
	local mx, my, mz = H.get_xyz(me)
	local tx, ty, tz = H.get_xyz(target)
	if not mx or not tx then
		return false
	end
	local tname = NPC.GetUnitName(target)
	local my_team = Entity.GetTeamNum(me)
	local hull = H.get_hull(target)
	local ping = H.get_ping()
	if state.active_mode == "COMBO" and cfg.play_style ~= 0 then
		local focused = dist <= 420 or H.get_mag_rem(target, now) > 0 or cc.hard_cc_rem > 0 or H.get_hp_pct(target) < 0.35
		burst_mode = burst_mode and focused
		if not focused and cfg.play_style == 2 and not H.is_self_channelling(target) then instant_only = true end
	end
	local linken = H.is_linkens_protected(target)
	local reflect = cfg.reflect_safe and H.is_spell_reflect_active(target)
	local avoid = H.avoid_return(me, target)
	local has_purge = false
	if (cfg.neutrals_enable and H.is_neutral_enabled("item_heavy_blade") and H.find_hero_item(me, "item_heavy_blade"))
		or (not instant_only and ((H.is_combo_item_enabled("item_nullifier") and H.find_hero_item(me, "item_nullifier"))
		or (H.is_combo_item_enabled("item_cyclone") and H.find_hero_item(me, "item_cyclone"))
		or (H.is_combo_item_enabled("item_wind_waker") and H.find_hero_item(me, "item_wind_waker")))) then
		has_purge = H.has_purgeable_buff(target, my_team, now)
	end
	local popped = false
	state.orders.last_cast_lock = 0
	local function try_target_item(it, nm, allow_bkb, allow_reflect, why)
		if not it or not H.is_item_ready(me, it, mana, false) then
			return false
		end
		if cc.is_bkb and not allow_bkb then
			return false
		end
		if reflect and not allow_reflect then
			return false
		end
		local rng = H.get_item_enemy_range(me, it, nm)
		if dist > (rng + hull - 10) then
			return false
		end
		if linken then
			if H.try_pop_linken(me, target, now, mana) then
				popped = true
				return true
			end
			return false
		end
		if H.order_cast_target(me, it, target, false) then
			H.trace(nm, tname, "CAST", why, now)
			return true
		end
		return false
	end
	local function try_point_item(it, nm, px, py, allow_bkb, why)
		if not it or not H.is_item_ready(me, it, mana, false) then
			return false
		end
		if cc.is_bkb and not allow_bkb then
			return false
		end
		local rng = H.get_item_enemy_range(me, it, nm)
		local pd = H.dist2d_xy(mx, my, px, py)
		if pd > (rng + hull - 5) then
			return false
		end
		local cx, cy = px, py
		if pd > (rng - 15) and pd > 0.001 then
			local udx, udy = H.unit_dir(px - mx, py - my)
			cx = mx + udx * (rng - 15)
			cy = my + udy * (rng - 15)
		end
		local radius = item_damage_radius(it, nm)
		if radius and area_return_risk(me, target, cx, cy, radius) then return false end
		if H.order_cast_pos(me, it, cx, cy, tz, false) then
			H.trace(nm, tname, "CAST", why, now)
			return true
		end
		return false
	end

	if cfg.neutrals_enable and H.is_neutral_enabled("item_heavy_blade") then
		local hb = H.find_hero_item(me, "item_heavy_blade")
		if H.is_item_ready(me, hb, mana, false) then
			if H.is_rooted(me) then
				if H.order_cast_pos(me, hb, mx, my, mz, false) then
					H.trace("item_heavy_blade", tname, "CAST", "self_dispel", now)
					return true
				end
			elseif (not cc.is_bkb) and not avoid and has_purge then
				if try_point_item(hb, "item_heavy_blade", tx, ty, false, "purge_buff") then
					return true
				end
			end
		end
	end

	local pending = H.pending_control(target, now)
	local blade, why = H.abyssal_candidate(me, target, cc, dist, now, mana, false)
	if blade then
		if linken then
			if H.try_pop_linken(me, target, now, mana) then return "popped" end
		elseif H.order_cast_target(me, blade, target, false) then
			H.trace("item_abyssal_blade", tname, "CAST", why, now)
			return true
		end
	end
	local wait_cc = pending or (cfg.chain_cc and (cc.hard_cc_rem > 0.15 or cc.silence_rem > 0.25))
	if not wait_cc and H.is_combo_item_enabled("item_sheepstick") and cc.hard_cc_rem <= 0.15 then
		local it, nm = H.find_hero_item(me, "item_sheepstick")
		if try_target_item(it, nm, false, false, "hex") then
			return popped and "popped" or true
		end
	end

	if not wait_cc and not avoid and (cc.silence_rem <= 0.25 or burst_mode) then
		if H.is_combo_item_enabled("item_bloodthorn") then
			local it, nm = H.find_hero_item(me, "item_bloodthorn")
			if try_target_item(it, nm, false, false, "silence") then
				return popped and "popped" or true
			end
		end
		if H.is_combo_item_enabled("item_orchid") then
			local it, nm = H.find_hero_item(me, "item_orchid")
			if try_target_item(it, nm, false, false, "silence") then
				return popped and "popped" or true
			end
		end
	end

	if not pending and (not cfg.chain_cc or cc.hard_cc_rem <= 0.15) and ((not cc.is_immobile) or cc.root_rem <= 0.15) then
		if H.is_combo_item_enabled("item_gungir") then
			local it, nm = H.find_hero_item(me, "item_gungir")
			if it and H.is_item_ready(me, it, mana, false) then
				local px, py = H.predict_pos(target, (dist / 1500) + ping, now)
				if try_point_item(it, nm, px or tx, py or ty, false, "aoe_root") then
					return true
				end
			end
		end
		if H.is_combo_item_enabled("item_rod_of_atos") then
			local it, nm = H.find_hero_item(me, "item_rod_of_atos")
			if try_target_item(it, nm, false, false, "root") then
				return popped and "popped" or true
			end
		end
	end

	if instant_only then
		return false
	end

	if state.active_mode == "COMBO" and not avoid and not pending and not cc.is_bkb and not cc.hard_unknown
		and cc.hard_cc_rem <= 0.15 and cc.root_rem <= 0.15 and not cc.is_immobile
		and dist > 265 and not H.target_in_zone(target) and not H.pull_in_flight(me,target,now) then
		local harpoon = dist > 410 and H.is_combo_item_enabled("item_harpoon") and H.find_hero_item(me,"item_harpoon")
		local slow = H.is_combo_item_enabled("item_diffusal_blade") and H.find_hero_item(me,"item_diffusal_blade")
		local upgrade = H.is_combo_item_enabled("item_disperser") and H.find_hero_item(me,"item_disperser")
		if (harpoon or slow or upgrade) and not H.is_self_channelling(target)
			and (roll_blocked or not (H.is_ab_enabled(K.AB_W) and H.is_ability_ready(state.ab.w,mana) and not H.is_silenced(me) and not H.is_rooted(me))) then
			if harpoon and not roll_blocked and not H.is_rooted(me) and not H.has_state_safe(me,"MODIFIER_STATE_TETHERED")
				and not H.is_target_in_ally_cc(target) and not H.fight_context(me,target,now).reason
				and not H.entry_blocked(me,tx,ty,false,now) and H.insec_floor((mx+tx)*0.5,(my+ty)*0.5,mz)
				and H.allow_combo_chase(me,target,dist,now,tx,ty,tz) then
				local support, danger, tower = H.entry_allies(me,target,{aim_x=tx,aim_y=ty,dir_x=(tx-mx)/dist,
					dir_y=(ty-my)/dist,max_dist=dist*0.5,t_hit=0.3},now)
				if not tower and danger <= support and H.get_hp_pct(me) >= 0.35
					and try_target_item(harpoon,"item_harpoon",false,false,"chase_pull") then
					if popped then return "popped" end
					local arrival = dist / math.max(1,H.ab_val(harpoon,"projectile_speed",2000))
					local travel = H.ab_val(harpoon,"pull_duration",0.30)
					state.combo.pull = {me=me,target=target,at=now,until_at=now+math.min(1.25,arrival+travel+ping+0.04)}
					return true
				end
			end
			if (slow or upgrade) and NPC.IsRunning and NPC.IsRunning(target) and not H.is_rooted(me)
				and not NPC.HasModifier(target,"modifier_item_diffusal_blade_slow")
				and not NPC.HasModifier(target,"modifier_item_disperser_slow") then
				if try_target_item(slow,"item_diffusal_blade",false,false,"chase_slow")
					or try_target_item(upgrade,"item_disperser",false,false,"chase_slow") then return popped and "popped" or true end
			end
		end
	end

	local hp_pct = H.get_hp_pct(target)
	if H.is_combo_item_enabled("item_nullifier") and (has_purge or burst_mode or hp_pct < 0.85) then
		if not NPC.HasModifier(target, K.ITEM_DEBUFF_MODS.item_nullifier) then
			local it, nm = H.find_hero_item(me, "item_nullifier")
			if try_target_item(it, nm, false, false, "nullifier") then
				return popped and "popped" or true
			end
		end
	end

	if not cc.is_bkb and not avoid and urn_ready(me, now) then
		local dot_ids = K.DOT_ITEM_IDS
		for i = 1, #dot_ids do
			local id = dot_ids[i]
			if H.is_combo_item_enabled(id) and not NPC.HasModifier(target, K.ITEM_DEBUFF_MODS[id]) then
				local it = H.find_hero_item(me, id)
				if H.is_item_ready(me, it, mana, true) then
					local rng = H.get_item_enemy_range(me, it, id)
					if dist <= (rng + hull - 10) then
						if id == "item_essence_distiller" and reflect then
							local px, py = tx, ty
							if dist > rng - 15 then
								local dx, dy = H.unit_dir(tx - mx, ty - my)
								px, py = mx + dx * (rng - 15), my + dy * (rng - 15)
							end
							if not area_return_risk(me, target, px, py, H.ab_val(it, "latch_range", 450)) and H.order_cast_pos(me, it, px, py, tz, false) then
								state.orders.urn_until = now + 0.16 + ping
								H.trace(id, tname, "CAST", "distiller_ground", now)
								return true
							end
						elseif not reflect then
							if H.order_cast_target(me, it, target, false) then
								state.orders.urn_until = now + 0.16 + ping
								H.trace(id, tname, "CAST", "dot", now)
								return true
							end
						end
					end
				end
			end
		end
	end

	if not avoid and H.is_combo_item_enabled("item_blood_grenade") and (not cc.is_bkb) and not NPC.HasModifier(target, K.ITEM_DEBUFF_MODS.item_blood_grenade) then
		local it = H.find_hero_item(me, "item_blood_grenade")
		if H.is_item_ready(me, it, mana, true) and H.can_cast_blood_grenade(me, it) then
			local px, py, windup = H.grenade_point(me, target, it, mx, my, tx, ty, ping, now)
			if px and try_point_item(it, "item_blood_grenade", px, py, false, "grenade") then
				state.orders.last_cast_lock = now + windup + 0.04
				return true
			end
		end
	end

	local pending_ethereal = H.await_ethereal(me, target, now)
	if not avoid and not pending_ethereal and H.is_combo_item_enabled("item_ethereal_blade") and not NPC.HasModifier(target, K.ITEM_DEBUFF_MODS.item_ethereal_blade) then
		local it, nm = H.find_hero_item(me, "item_ethereal_blade")
		if it and not (state.auto_action == "COMBO" and H.fight_context(me, target, now).reason)
			and try_target_item(it, nm, false, false, "eblade") then
			if not popped then
				local flight = dist / H.ab_val(it, "projectile_speed", 1400)
				state.orders.ethereal = { owner = me, target = target, at = now, expiry = now + flight + ping + 0.10 }
			end
			return popped and "popped" or true
		end
	end

	if not avoid and H.is_combo_item_enabled("item_dagon") then
		local it, nm = H.find_hero_item(me, "item_dagon")
		if (not pending_ethereal or H.dagon_lethal(target, it, nm)) and try_target_item(it, nm, false, false, "dagon") then
			return popped and "popped" or true
		end
	end

	if cc.hard_cc_rem <= 0.2 then
		local dis_ids = K.DISARM_ITEM_IDS
		for i = 1, #dis_ids do
			local id = dis_ids[i]
			if H.is_combo_item_enabled(id) and not NPC.HasModifier(target, K.ITEM_DEBUFF_MODS[id]) then
				local it, nm = H.find_hero_item(me, id)
				if try_target_item(it, nm, false, false, "disarm") then
					return popped and "popped" or true
				end
			end
		end
	end

	if not avoid and (not cc.is_bkb) and (cc.hard_cc_rem >= 1.5 or cc.root_rem >= 1.5) then
		local ch_ids = K.CHANNEL_STUN_IDS
		for i = 1, #ch_ids do
			local id = ch_ids[i]
			if H.is_combo_item_enabled(id) then
				local it, nm = H.find_hero_item(me, id)
				if try_point_item(it, nm, tx, ty, false, "channel_stun") then
					return true
				end
			end
		end
	end

	if not pending and not avoid and (not cc.is_bkb) and not H.is_target_in_ally_cc(target) then
		local want_eul = H.is_self_channelling(target)
			or (has_purge and cc.hard_cc_rem <= 0.1)
			or (cc.hard_cc_rem <= 0.1 and cc.silence_rem <= 0.1 and state.ab.w and Ability and type(Ability.GetCooldown) == "function" and Ability.GetCooldown(state.ab.w) <= 1.8)
		if want_eul then
			local eul_ids = K.EUL_ITEM_IDS
			for i = 1, #eul_ids do
				local id = eul_ids[i]
				if H.is_combo_item_enabled(id) then
					local it, nm = H.find_hero_item(me, id)
					if it and (state.auto_action ~= "COMBO" or H.is_self_channelling(target) or not H.fight_context(me, target, now).reason)
						and try_target_item(it, nm, false, false, "eul_setup") then
						return popped and "popped" or true
					end
				end
			end
		end
	end

	if not cfg.neutrals_enable then
		return false
	end
	if not avoid and H.is_neutral_enabled("item_brick") then
		local it, nm = H.find_hero_item(me, "item_brick")
		if try_target_item(it, nm, false, false, "neutral_brick") then
			return popped and "popped" or true
		end
	end
	if not avoid and H.is_neutral_enabled("item_crippling_crossbow") and not NPC.HasModifier(target, K.ITEM_DEBUFF_MODS.item_crippling_crossbow) then
		local it, nm = H.find_hero_item(me, "item_crippling_crossbow")
		if try_target_item(it, nm, false, false, "neutral_crossbow") then
			return popped and "popped" or true
		end
	end
	if not avoid and H.is_neutral_enabled("item_fallen_sky") and not H.is_rooted(me) and not cc.is_bkb and not H.target_in_zone(target) then
		if cc.hard_cc_rem >= 0.8 or cc.root_rem >= 0.8 or dist <= 320 then
			local it, nm = H.find_hero_item(me, "item_fallen_sky")
			if try_point_item(it, nm, tx, ty, false, "neutral_fallen_sky") then
				return true
			end
		end
	end
	if not avoid and not cc.is_bkb and H.is_neutral_enabled("item_pogo_stick") and not H.is_rooted(me) and dist >= 350 and dist <= 850 and not H.target_in_zone(target) then
		local it = H.find_hero_item(me, "item_pogo_stick")
		if H.is_item_ready(me, it, mana, false) and NPC and type(NPC.FindRotationAngle) == "function" then
			local ang = NPC.FindRotationAngle(me, Vector(tx, ty, tz))
			if type(ang) == "number" and math.abs(ang) <= 0.35 then
				if H.order_cast_no_target(me, it, now, false) then
					H.trace("item_pogo_stick", tname, "CAST", "neutral_hop", now)
					return true
				end
			end
		end
	end
	if not cc.is_bkb and H.is_neutral_enabled("item_psychic_headband") and insec_dir_x ~= nil and insec_dir_y ~= nil and not H.is_target_in_ally_cc(target) then
		local udx, udy = H.unit_dir(tx - mx, ty - my)
		local dot = udx * insec_dir_x + udy * insec_dir_y
		if dot >= 0.70 then
			local it, nm = H.find_hero_item(me, "item_psychic_headband")
			if try_target_item(it, nm, false, false, "neutral_push") then
				return popped and "popped" or true
			end
		end
	end
	return false
end

function H.stop_return_attack(me, now)
	local ord = state.orders
	local target = ord.last_attack
	if not target or not me or not now or ord.cancelled or not ord.attack_seq or ord.attack_seq ~= ord.serial
		or not ord.attack_at or now < ord.attack_at or (state.last_user_input_at and state.last_user_input_at > ord.attack_at)
		or not Entity.IsEntity(me) or not Entity.IsAlive(me) or not H.is_valid_enemy_hero(target, Entity.GetTeamNum(me))
		or not H.avoid_return(me, target) then return false end
	if H.foreign_busy(me, now) or state.roll.watching or H.is_rolling(me) or now < H.max_cast_lock_until() or H.is_self_channelling(me)
		or H.is_stunned_or_hexed(me) or not NPC.IsAttacking or not NPC.IsAttacking(me)
		or (Input and Input.IsInputCaptured and Input.IsInputCaptured()) then return false end
	local ab = H.ensure_es_abilities(me)
	if H.is_ab_in_phase(ab.w) or H.is_ab_in_phase(ab.e) or H.is_ab_in_phase(ab.r)
		or H.is_ab_in_phase(ab.f) or H.is_ab_in_phase(ab.q) then return false end
	if not H.order_stop(me) then return false end
	ord.last_attack, ord.attack_seq = nil, nil
	H.trace("attack", NPC.GetUnitName(target), "STOP", "blade_mail", now)
	return true
end

function H.try_orbwalk(me, target, dist, now)
	if not cfg.orbwalk or not me or not target or H.is_stunned_or_hexed(me) or H.avoid_return(me, target) then
		return false
	end
	local tx, ty, tz = H.get_xyz(target)
	if not tx then
		return false
	end
	local base_ar = (NPC and type(NPC.GetAttackRange) == "function") and (NPC.GetAttackRange(me) or 150) or 150
	local bonus_ar = (NPC and type(NPC.GetAttackRangeBonus) == "function") and (NPC.GetAttackRangeBonus(me) or 0) or 0
	local atk_r = base_ar + bonus_ar + H.get_hull(me) + H.get_hull(target)
	if dist > atk_r and (H.pull_in_flight(me,target,now) or not H.allow_combo_chase(me, target, dist, now, tx, ty, tz)) then return false end
	local disarmed = H.is_disarmed(me)
	local atk_imm = H.has_state_safe(target, "MODIFIER_STATE_ATTACK_IMMUNE")
	if (not disarmed) and (not atk_imm) and dist <= (atk_r + 140) then
		local already = NPC and type(NPC.IsAttacking) == "function" and NPC.IsAttacking(me) == true
		local ord = state.orders
		local ts = tonumber(now) or 0
		if already and not ord.last_attack and dist <= atk_r + 20
			and not (state.combo.focus and state.combo.focus.target == target) then return false end
		if ord.last_attack == target and ts >= (ord.attack_at or -100) then
			if already or ts - ord.attack_at < 0.18 then return false end
		end
		if not H.order_attack_target(me, target) then return false end
		ord.last_attack, ord.attack_at, ord.attack_seq = target, ts, ord.serial
		return true
	end
	if H.is_rooted(me) then
		return false
	end
	if state.active_mode == "COMBO" and cfg.items_enable and dist > atk_r + 165 and not H.is_muted(me)
		and H.is_combo_item_enabled("item_phase_boots") and not H.has_state_safe(me,"MODIFIER_STATE_INVISIBLE")
		and not H.entry_blocked(me,tx,ty,false,now) then
		local boots = H.find_hero_item(me,"item_phase_boots")
		if boots and H.is_item_ready(me,boots,NPC.GetMana(me) or 0,false)
			and not NPC.HasModifier(me,"modifier_item_phase_boots_active") and H.order_cast_no_target(me,boots,now,false) then
			H.trace("item_phase_boots", NPC.GetUnitName(target), "CAST", "chase", now)
			return true
		end
	end
	local px, py = H.predict_pos(target, 0.2, now)
	local gx, gy = px or tx, py or ty
	local ts = tonumber(now) or 0
	local ord = state.orders
	if ts >= ord.last_move_at and (ts - ord.last_move_at) < 0.08 and H.dist2d_xy(gx, gy, ord.last_move_x, ord.last_move_y) < 40 then
		return false
	end
	if H.order_move_pos(me, gx, gy, tz) then
		ord.last_attack = nil
		ord.last_move_at = ts
		ord.last_move_x = gx
		ord.last_move_y = gy
		return true
	end
	return false
end

function H.is_petrified(unit)
	return unit and NPC.HasModifier and (NPC.HasModifier(unit, K.MOD_PETRIFY) == true or NPC.HasModifier(unit, K.MOD_PETRIFY_ALT) == true) or false
end

function H.is_debuff_immune(npc)
	if not npc or not Entity or not Entity.IsEntity(npc) then
		return false
	end
	if NPC and type(NPC.HasState) == "function" and Enum and Enum.ModifierState and Enum.ModifierState.MODIFIER_STATE_DEBUFF_IMMUNE ~= nil then
		if NPC.HasState(npc, Enum.ModifierState.MODIFIER_STATE_DEBUFF_IMMUNE) then
			return true
		end
	end
	return false
end

function H.is_valid_enemy_hero(ent, my_team)
	if not ent or not Entity or not Entity.IsEntity(ent) then
		return false
	end
	if my_team ~= nil and Entity.GetTeamNum(ent) == my_team then
		return false
	end
	if not Entity.IsHero(ent) then
		return false
	end
	if not Entity.IsAlive(ent) then
		return false
	end
	if Entity.IsDormant(ent) then
		return false
	end
	if NPC.IsIllusion(ent) then
		return false
	end
	if type(NPC.IsMeepoClone) == "function" and NPC.IsMeepoClone(ent) then
		return false
	end
	return true
end

function H.get_es_abilities(me)
	local ab = state.ab
	if not me or not NPC or type(NPC.GetAbility) ~= "function" then
		ab.owner = nil
		ab.q = nil
		ab.w = nil
		ab.e = nil
		ab.d = nil
		ab.f = nil
		ab.r = nil
		return ab
	end
	ab.owner = me
	ab.q = NPC.GetAbility(me, K.AB_Q)
	ab.w = NPC.GetAbility(me, K.AB_W)
	ab.e = NPC.GetAbility(me, K.AB_E)
	ab.d = NPC.GetAbility(me, K.AB_D)
	ab.f = NPC.GetAbility(me, K.AB_F)
	ab.r = NPC.GetAbility(me, K.AB_R)
	return ab
end

function H.get_stone_charges(me)
	if not me then
		return 0
	end
	local ab = state.ab
	local d = ab.d
	if ab.owner ~= me or not d or (Entity and type(Entity.IsEntity) == "function" and not Entity.IsEntity(d)) then
		ab.owner = me
		ab.q = nil
		ab.w = nil
		ab.e = nil
		ab.f = nil
		ab.r = nil
		if NPC and type(NPC.GetAbility) == "function" then
			d = NPC.GetAbility(me, K.AB_D)
		else
			d = nil
		end
		ab.d = d
	end
	if not d or not Ability or type(Ability.GetCurrentCharges) ~= "function" then
		return 0
	end
	local ch = Ability.GetCurrentCharges(d)
	if type(ch) ~= "number" or ch < 0 then
		return 0
	end
	return ch
end

function H.is_rolling(me)
	if not me or not NPC or type(NPC.HasModifier) ~= "function" then
		return false
	end
	return NPC.HasModifier(me, K.MOD_ROLL) == true
end

function H.target_penalty(me, target, distance, now)
	if distance <= 45 then return 0 end
	if H.avoid_return(me, target) then return 140 end
	local cc = H.get_unit_cc_rem(target, now)
	return cc.is_bkb and 95 or 0
end

function H.acquire_target(me, mode_state, combat_now, reach)
	if not me or not mode_state then
		return nil
	end
	if mode_state == state.combo and cfg.target_mode ~= 1 then
		local focus = state.combo.focus
		local target = focus and focus.target or (state.auto_action == "COMBO" and state.auto_target)
		if focus or target then
			if not target or (focus and (focus.ended or focus.hidden_at)) or not H.is_valid_enemy_hero(target, Entity.GetTeamNum(me)) then return nil end
			mode_state.target = target
			return target
		end
	end
	local mx, my = H.get_xyz(me)
	if not mx then
		return nil
	end
	local cx, cy = mx, my
	if Input and type(Input.GetWorldCursorPos) == "function" then
		local cpos = Input.GetWorldCursorPos()
		if cpos and cpos.x ~= nil and cpos.y ~= nil then
			cx, cy = cpos.x, cpos.y
		end
	end
	local my_team = Entity.GetTeamNum(me)
	local rad = cfg.cursor_radius or 700
	local sticky = mode_state.target
	local locked = mode_state == state.combo and state.auto_action == "COMBO" and state.auto_target
	local prefer = not locked and (combat_now or (mode_state == state.combo and (state.frame_in_update and state.frame_now or GameRules.GetGameTime())))
	if locked and (sticky ~= locked or not H.is_valid_enemy_hero(locked, my_team)) then
		mode_state.target = nil
		return nil
	end
	local sticky_cd = 999999
	local sticky_ok = false
	if sticky and H.is_valid_enemy_hero(sticky, my_team) then
		local sx, sy = H.get_xyz(sticky)
		if sx then
			local sd_me = H.dist2d_xy(mx, my, sx, sy)
			local sd_cur = H.dist2d_xy(cx, cy, sx, sy)
			if sd_me <= 1900 and sd_cur <= (rad + 450) then
				sticky_ok = true
				sticky_cd = sd_cur
			end
		end
	end
	local best, best_cd, best_score, sticky_penalty = nil, rad + 0.001, math.huge, 0
	local heroes = H.heroes()
	for i = 1, #heroes do
		local e = heroes[i]
		if H.is_valid_enemy_hero(e, my_team) then
			local ex, ey = H.get_xyz(e)
			if ex then
				local dc = H.dist2d_xy(cx, cy, ex, ey)
				if dc <= rad and (dc < best_score or e == sticky) and (not reach or H.dist2d_xy(mx, my, ex, ey) <= reach) then
					local penalty = prefer and H.target_penalty(me, e, dc, prefer) or 0
					if e == sticky then sticky_penalty = penalty end
					if dc + penalty < best_score then best, best_cd, best_score = e, dc, dc + penalty end
				end
			end
		end
	end
	if locked then
		if sticky_ok and best == locked then return locked end
		return nil
	end
	if sticky_ok then
		if best and best ~= sticky and ((best_cd < 180 and best_cd < (sticky_cd * 0.45))
			or (prefer and best_cd <= 45 and best_cd < sticky_cd)
			or (sticky_penalty > 0 and best_score < sticky_cd + sticky_penalty)) then
			mode_state.target = best
			return best
		end
		return sticky
	end
	mode_state.target = best
	return best
end

function H.get_fountain_pos(my_team)
	local cache = state.insec.fountains
	if cache and cache[my_team] then
		return cache[my_team].x, cache[my_team].y
	end
	local raw = (NPCs and type(NPCs.GetAll) == "function") and NPCs.GetAll() or {}
	for i = 1, #raw do
		local u = raw[i]
		if u and Entity and Entity.IsEntity(u) and Entity.GetTeamNum(u) == my_team and NPC and type(NPC.GetUnitName) == "function" and NPC.GetUnitName(u) == "dota_fountain" then
			local fx, fy = H.get_xyz(u)
			if fx then
				if cache then
					cache[my_team] = { x = fx, y = fy }
				end
				return fx, fy
			end
		end
	end
	if my_team == 2 then
		return K.FOUNTAIN_RADIANT.x, K.FOUNTAIN_RADIANT.y
	end
	return K.FOUNTAIN_DIRE.x, K.FOUNTAIN_DIRE.y
end

function H.find_nearest_ally_tower(tx, ty, my_team)
	local raw = nil
	if Towers and type(Towers.GetAll) == "function" then
		raw = Towers.GetAll()
	elseif NPCs and type(NPCs.GetAll) == "function" then
		raw = NPCs.GetAll()
	else
		return nil, nil, nil, 999999
	end
	local best_t, bx, by, bd = nil, nil, nil, 999999
	for i = 1, #raw do
		local u = raw[i]
		local is_tw = u and Entity and Entity.IsEntity(u) and Entity.IsAlive(u) and Entity.GetTeamNum(u) == my_team
		if is_tw and NPC and type(NPC.IsTower) == "function" and not (Towers and type(Towers.GetAll) == "function") then
			is_tw = NPC.IsTower(u) == true
		end
		if is_tw then
			local ux, uy = H.get_xyz(u)
			if ux then
				local d = H.dist2d_xy(tx, ty, ux, uy)
				if d < bd then
					best_t = u
					bx = ux
					by = uy
					bd = d
				end
			end
		end
	end
	return best_t, bx, by, bd
end

function H.update_selected_ally(me)
	if not me then
		return
	end
	local ins = state.insec
	local my_team = Entity.GetTeamNum(me)
	if Players and type(Players.GetLocal) == "function" and Player and type(Player.GetSelectedUnits) == "function" then
		local pl = Players.GetLocal()
		if pl then
			local sel = Player.GetSelectedUnits(pl)
			if type(sel) == "table" and #sel == 1 then
				local u = sel[1]
				if u and u ~= me and Entity.IsEntity(u) and Entity.IsHero(u) and Entity.IsAlive(u) and Entity.GetTeamNum(u) == my_team and (not NPC.IsIllusion(u)) then
					ins.selected_ally = u
					return
				end
			end
		end
	end
	local cur = ins.selected_ally
	if cur and ((not Entity.IsEntity(cur)) or (not Entity.IsAlive(cur)) or Entity.GetTeamNum(cur) ~= my_team) then
		ins.selected_ally = nil
	end
end

function H.get_ally_dps(ally)
	if not ally then
		return 0
	end
	local dmg = (NPC and type(NPC.GetTrueDamage) == "function") and (NPC.GetTrueDamage(ally) or 0) or 0
	local spa = (NPC and type(NPC.GetSecondsPerAttack) == "function") and (NPC.GetSecondsPerAttack(ally, false) or 1.0) or 1.0
	if type(dmg) ~= "number" or dmg < 0 then
		dmg = 0
	end
	if type(spa) ~= "number" or spa < 0.25 then
		spa = 0.25
	end
	return dmg / spa
end

function H.score_insec_ally(ally, target, kick_dist, heroes, my_team, now)
	local ax, ay = H.get_xyz(ally)
	local tx, ty = H.get_xyz(target)
	if not ax or not tx then
		return -999999
	end
	local hp_pct = H.get_hp_pct(ally)
	local dps = H.get_ally_dps(ally)
	local atk_r = (NPC and type(NPC.GetAttackRange) == "function") and (NPC.GetAttackRange(ally) or 150) or 150
	local d = H.dist2d_xy(ax, ay, tx, ty)
	local score = dps * 1.15 + hp_pct * 80
	if hp_pct < 0.22 then
		score = score - 500
	end
	local cc = H.get_unit_cc_rem(ally, now)
	if cc.hard_cc_rem > 0.5 then
		score = score - 250
	end
	if d <= (kick_dist + atk_r + 250) then
		score = score + 140
	else
		score = score - (d - (kick_dist + atk_r + 250)) * 0.25
	end
	local cluster = 0
	if type(heroes) == "table" then
		for i = 1, #heroes do
			local o = heroes[i]
			if o ~= ally and o and Entity.IsEntity(o) and Entity.IsHero(o) and Entity.IsAlive(o) and Entity.GetTeamNum(o) == my_team and (not NPC.IsIllusion(o)) then
				local ox, oy = H.get_xyz(o)
				if ox and H.dist2d_xy(ax, ay, ox, oy) <= 600 then
					cluster = cluster + 1
				end
			end
		end
	end
	return score + cluster * 65
end

function H.ability_mana(ab, fallback)
	if ab and Ability and type(Ability.GetManaCost) == "function" then
		local cost = Ability.GetManaCost(ab)
		if type(cost) == "number" and cost > 0 then return cost end
	end
	return fallback
end

function H.insec_floor(x, y, z)
	return GridNav and type(GridNav.IsTraversable) == "function" and GridNav.IsTraversable(Vector(x, y, z or 0)) == true
end

function H.score_kick_spot(me, target, ally, tx, ty, lx, ly)
	local heroes, team = H.heroes(), Entity.GetTeamNum(me)
	local score = 0
	for i = 1, #heroes do
		local u = heroes[i]
		if u ~= me and u ~= target and u and Entity.IsEntity(u) and Entity.IsAlive(u) and not Entity.IsDormant(u) and not NPC.IsIllusion(u) then
			local x, y = H.get_xyz(u)
			if x then
				local dist = H.dist2d_xy(lx, ly, x, y)
				if Entity.GetTeamNum(u) == team then
					if cfg.insec_protect_ranged and dist < 320 and NPC.IsRanged(u) and (not NPC.IsRanged(target) or H.get_hp_pct(u) < 0.5)
						and (u == ally or dist < H.dist2d_xy(tx, ty, x, y)) then return nil end
					if u ~= ally and dist < (NPC.GetAttackRange(u) or 150) + 60 and H.get_hp_pct(u) >= 0.30 and not H.is_disarmed(u) then score = score + 55 end
				elseif dist < 450 then
					score = score - 125
				end
			end
		end
	end
	return score
end

function H.record_insec_destination(target, dest, now, aghs, preview)
	if not dest then
		if not preview then
			local ins = state.insec
			ins.vec_x, ins.vec_y, ins.land_x, ins.land_y = 0, 0, 0, 0
			ins.label, ins.ally = "", nil
			local attempt = state.hud and state.hud.attempt
			if attempt and attempt.plan and attempt.plan.kind == "INSEC" then attempt.plan = nil end
		end
		return
	end
	if not preview then
		local ins = state.insec
		ins.vec_x, ins.vec_y = dest.dir_x, dest.dir_y
		ins.land_x, ins.land_y = dest.land_x, dest.land_y
		ins.label, ins.ally = dest.label, dest.ally
	end
	if H.hud_plan then H.hud_plan("INSEC", target, dest.land_x, dest.land_y, now, dest.ally, dest.distance, dest.label, aghs) end
end

function H.pick_insec_ally(me, target, kick_dist, now, prio_mode)
	local tx, ty = H.get_xyz(target)
	if not tx then
		return nil
	end
	local my_team = Entity.GetTeamNum(me)
	local heroes = H.heroes()
	if prio_mode == 3 then
		local sa = state.insec.selected_ally
		if sa and sa ~= me and Entity.IsEntity(sa) and Entity.IsHero(sa) and Entity.IsAlive(sa) and Entity.GetTeamNum(sa) == my_team
			and not Entity.IsDormant(sa) and not NPC.IsIllusion(sa) and H.get_xyz(sa) then
			return sa
		end
		return nil
	end
	local best, best_val = nil, -999999
	for i = 1, #heroes do
		local a = heroes[i]
		if a ~= me and a and Entity.IsEntity(a) and Entity.IsHero(a) and Entity.IsAlive(a) and (not Entity.IsDormant(a)) and Entity.GetTeamNum(a) == my_team and (not NPC.IsIllusion(a)) then
			local ax, ay = H.get_xyz(a)
			if ax then
				local d = H.dist2d_xy(tx, ty, ax, ay)
				if d <= (kick_dist + 1200) then
					local val = 0
					if prio_mode == 1 then
						val = H.get_ally_dps(a) - d * 0.02
					elseif prio_mode == 2 then
						val = -d
					else
						val = H.score_insec_ally(a, target, kick_dist, heroes, my_team, now)
					end
					if val > best_val then
						best_val = val
						best = a
					end
				end
			end
		end
	end
	return best
end

function H.calc_insec_destination(me, target, kick_dist, now, silent, forced_ally)
	local tx, ty = H.get_xyz(target)
	if not tx then
		return nil
	end
	local my_team = Entity.GetTeamNum(me)
	local vec_mode = forced_ally and 1 or cfg.insec_vector or 0
	local prio_mode = cfg.insec_ally_prio or 0
	local dest_x, dest_y, label, chosen_ally = nil, nil, "fountain", nil
	local fx, fy = H.get_fountain_pos(my_team)
	local d_fount = H.dist2d_xy(tx, ty, fx, fy)
	local tw, twx, twy, d_tw
	if not forced_ally then tw, twx, twy, d_tw = H.find_nearest_ally_tower(tx, ty, my_team) end

	if vec_mode == 3 then
		if Input and type(Input.GetWorldCursorPos) == "function" then
			local cp = Input.GetWorldCursorPos()
			if cp and cp.x ~= nil and cp.y ~= nil then
				dest_x, dest_y, label = cp.x, cp.y, "cursor"
			end
		end
		if not dest_x then
			dest_x, dest_y, label = fx, fy, "fountain"
		end
	elseif vec_mode == 2 then
		if tw and d_tw <= (kick_dist + 1200) then
			dest_x, dest_y, label = twx, twy, "tower"
		else
			dest_x, dest_y, label = fx, fy, "fountain"
		end
	elseif vec_mode == 1 then
		local ally = forced_ally or H.pick_insec_ally(me, target, kick_dist, now, prio_mode)
		if not ally then return nil end
		dest_x, dest_y = H.get_xyz(ally)
		label, chosen_ally = "ally", ally
	else
		local fount_thresh = (kick_dist >= 1500) and 2200 or (kick_dist + 450)
		if d_fount <= fount_thresh then
			dest_x, dest_y, label = fx, fy, "fountain"
		elseif tw and d_tw <= (kick_dist + 550) then
			dest_x, dest_y, label = twx, twy, "tower"
		else
			local ally = H.pick_insec_ally(me, target, kick_dist, now, prio_mode)
			if ally then
				local ax, ay = H.get_xyz(ally)
				dest_x, dest_y = ax, ay
				label = "ally"
				chosen_ally = ally
			else
				dest_x, dest_y, label = fx, fy, "fountain"
			end
		end
	end

	if dest_x == nil or dest_y == nil then return nil end
	local dx, dy, d0 = H.unit_dir(dest_x - tx, dest_y - ty)
	if d0 < 1 then dx, dy = 1, 0 end
	local _, _, tz = H.get_xyz(target)
	local smart = cfg.smart_landing and vec_mode ~= 3
	local shield = cfg.insec_protect_ranged and vec_mode ~= 3
	local ally_ar = chosen_ally and (NPC.GetAttackRange(chosen_ally) or 150) or 0
	local best
	local function consider(ux, uy, side)
		local x, y = tx + ux * kick_dist, ty + uy * kick_dist
		local distance = H.dist2d_xy(x, y, dest_x, dest_y)
		local safety = 0
		if smart or shield then
			safety = H.score_kick_spot(me, target, chosen_ally, tx, ty, x, y)
			if not safety then return end
		end
		if smart and chosen_ally and distance > ally_ar + 200 and distance >= d0 then return end
		local score = safety - distance - (side and 45 or 0)
		if chosen_ally and distance <= ally_ar + 50 then score = score + 250 end
		if best and best.score >= score then return end
		if side and (not H.insec_floor(x, y, tz) or not H.insec_floor(tx - ux * 95, ty - uy * 95, tz)) then return end
		if smart and not side and GridNav and GridNav.IsTraversable and not H.insec_floor(x, y, tz) then return end
		best = {
			x = x, y = y, land_x = x, land_y = y, dir_x = ux, dir_y = uy,
			label = label, ally = chosen_ally, distance = distance, score = score,
			tower = label == "tower" and tw or nil, start_distance = d0,
		}
	end
	consider(dx, dy, false)
	if d0 > 1 and (smart or (shield and not best)) then
		local off = math.max(340, math.min(500, ally_ar - 65))
		local cs = H.clamp((d0*d0 + kick_dist*kick_dist - off*off)/(2*d0*kick_dist), 0.50, 0.995)
		local sn = math.sqrt(1 - cs * cs)
		consider(dx*cs - dy*sn, dy*cs + dx*sn, true)
		consider(dx*cs + dy*sn, dy*cs - dx*sn, true)
	end
	if not silent then H.record_insec_destination(target, best, now, kick_dist > 1400, false) end
	return best
end

function H.choose_kick(me, target, now, spec, can_aghs, petrified, preview)
	local selected, aghs
	if not petrified and (not can_aghs or cfg.insec_vector ~= 3) then
		selected = H.calc_insec_destination(me, target, spec.unit_dist, now, true)
	end
	if can_aghs or petrified then
		local long = H.calc_insec_destination(me, target, spec.rock_dist, now, true)
		if long and (not selected or long.score > selected.score + 110 or (long.ally and long.ally == selected.ally and long.distance + 15 < selected.distance)) then
			selected, aghs = long, true
		elseif not selected and not petrified then
			selected = H.calc_insec_destination(me, target, spec.unit_dist, now, true)
		end
	end
	H.record_insec_destination(target, selected, now, aghs == true, preview)
	return selected, aghs == true
end

function H.preview_insec(me, now)
	local target = H.acquire_target(me, {})
	if not target or H.is_stunned_or_hexed(me) or H.is_silenced(me) then return end
	local tx, ty = H.get_xyz(target)
	local cp = Input.GetWorldCursorPos()
	if not cp or not tx or H.dist2d_xy(cp.x, cp.y, tx, ty) > 300 then return end
	local ab = H.ensure_es_abilities(me)
	ab.f = NPC.GetAbility(me, K.AB_F)
	local mana = NPC.GetMana(me) or 0
	if not H.is_ability_ready(ab.q, mana) or mana < H.ability_mana(ab.q, 100) then return end
	local petrified = H.is_petrified(target)
	local cc = H.get_unit_cc_rem(target, now)
	if not petrified and (cc.is_invuln or cc.is_bkb or H.is_target_in_ally_cc(target)) then return end
	local can_aghs = cfg.insec_use_aghs and H.has_scepter(me) and ab.f and not H.is_linkens_protected(target)
		and (not Ability.IsHidden or not Ability.IsHidden(ab.f)) and not (cfg.reflect_safe and H.is_spell_reflect_active(target))
		and H.is_ability_ready(ab.f, mana) and H.is_ability_ready(ab.q, mana)
		and mana >= H.ability_mana(ab.f, 150) + H.ability_mana(ab.q, 100)
	if cfg.two_keys and cfg.insec_vector ~= 3 then
		if petrified then return end
		if not H.is_ab_enabled(K.AB_Q) or H.is_linkens_protected(target) or H.is_spell_reflect_active(target) or H.avoid_return(me, target) then return end
		local spec = H.get_q_spec(me, ab.q)
		local mx, my = H.get_xyz(me)
		if not mx then return end
		local d = H.dist2d_xy(mx, my, tx, ty)
		if d > spec.search_aoe + 85 and mana >= H.ability_mana(ab.q, 100)
			and mana < H.ability_mana(ab.q, 100) + H.ability_mana(ab.f, 150) + H.ability_mana(ab.w, 50) then
			local _, _, tz = H.get_xyz(target)
			if H.auto_entry(me, target, now, mana, cc, mx, my, tx, ty, tz, d) == "w" then
				mana = mana - H.ability_mana(ab.w, 50)
				if mana < H.ability_mana(ab.q, 100) then return end
			end
		end
		local dest = H.auto_destination(me, target, spec, now, H.can_auto_f(me, mana), nil)
		if dest then H.record_insec_destination(target, dest, now, dest.long, true) end
		return dest, target, dest and dest.long
	end
	local dest, long = H.choose_kick(me, target, now, H.get_q_spec(me, ab.q), can_aghs, petrified, true)
	return dest, target, long
end

function H.choose_combo_opener(me, target, cc, dist, e_range, mana)
	local mode = cfg.combo_mode or 0
	if mode == 2 then
		return "W"
	end
	local e = state.ab.e
	local e_ready = H.is_ab_enabled(K.AB_E) and e and H.is_ability_ready(e, mana) and dist <= e_range and cc.silence_rem <= 0.25 and (not cc.is_bkb)
	if mode == 1 then
		return e_ready and "E" or "W"
	end
	if e_ready and cc.hard_cc_rem <= 0.15 then
		local un = NPC.GetUnitName(target)
		if K.ESCAPE_HEROES[un] then
			return "E"
		end
	end
	return "W"
end

function H.find_cross_silence_saver(me, main_target, e_range, now)
	if not cfg.cross_silence then
		return nil
	end
	local mx, my = H.get_xyz(me)
	local tx, ty = H.get_xyz(main_target)
	if not mx or not tx then
		return nil
	end
	local my_team = Entity.GetTeamNum(me)
	local best, best_d = nil, e_range + 0.001
	local heroes = H.heroes()
	for i = 1, #heroes do
		local e = heroes[i]
		if e ~= main_target and H.is_valid_enemy_hero(e, my_team) and K.SAVER_HEROES[NPC.GetUnitName(e)] then
			local ex, ey = H.get_xyz(e)
			if ex then
				local dm = H.dist2d_xy(mx, my, ex, ey)
				local dt = H.dist2d_xy(tx, ty, ex, ey)
				if dm <= e_range and dt <= 950 and dm < best_d then
					local ecc = H.get_unit_cc_rem(e, now)
					if (not ecc.is_bkb) and (not ecc.is_invuln) and ecc.silence_rem <= 0.25 and ecc.hard_cc_rem <= 0.25 and not H.avoid_return(me, e) then
						best = e
						best_d = dm
					end
				end
			end
		end
	end
	return best
end

function H.try_stone_burst_f(me, target, cc, now, mana, reserve)
	if not cfg.stone_burst_f or not H.is_ab_enabled(K.AB_F) or not H.has_scepter(me) or cc.is_bkb or cc.is_invuln or H.avoid_return(me, target) then
		return false
	end
	local f = state.ab.f
	if not f or (Ability and type(Ability.IsHidden) == "function" and Ability.IsHidden(f)) or not H.is_ability_ready(f, mana) then
		return false
	end
	local mx, my, mz = H.get_xyz(me)
	local tx, ty = H.get_xyz(target)
	if not mx or not tx then
		return false
	end
	local dist = H.dist2d_xy(mx, my, tx, ty)
	if dist > 620 then
		return false
	end
	local f_range = K.F_ALLY_STONE_RANGE + H.get_cast_bonus(me) - 15
	local st = state.stones
	for i = 1, st.n do
		local s = st.list[i]
		if s and s.ent and Entity.IsEntity(s.ent) and Entity.IsAlive(s.ent) then
			local dm = H.dist2d_xy(mx, my, s.x, s.y)
			local dt = H.dist2d_xy(tx, ty, s.x, s.y)
			if dm <= f_range and dt <= (K.F_AOE_RADIUS - 25) then
				if H.order_cast_target(me, f, s.ent, false) then
					H.trace("stone_burst_f", NPC.GetUnitName(target), "CAST", "own_stone_aoe", now)
					return "cast_f"
				end
			end
		end
	end
	if H.get_stone_charges(me) > (reserve + 1) and (now - state.combo.stone_burst_at) > 1.2 then
		local dx, dy = tx, ty
		local d_len = dist
		if d_len > 470 and d_len > 0.001 then
			local udx, udy = H.unit_dir(tx - mx, ty - my)
			dx = mx + udx * 470
			dy = my + udy * 470
		end
		if H.place_stone(me, dx, dy, mz, now, reserve + 1, false) then
			state.combo.stone_burst_at = now
			state.combo.stone_burst_x = dx
			state.combo.stone_burst_y = dy
			return "drop_d"
		end
	end
	return false
end

function H.remember_stone(me, target, action, plan, now, trade)
	local mx, my = H.get_xyz(me)
	local sx, sy = plan.stone_x, plan.stone_y
	if not mx or not sx or not target then return end
	local dx, dy, speed, dist
	if action == "Q" then
		dx, dy = H.unit_dir(plan.aim_x - mx, plan.aim_y - my)
		local q = H.get_q_spec(me, state.ab.q)
		speed, dist = q.speed, H.get_e_spec(me, state.ab.e).stone_range
	else
		dx, dy, dist = H.unit_dir(mx - sx, my - sy)
		speed = H.get_e_spec(me, state.ab.e).pull_speed
	end
	local c = {
		target = target, ent = plan.stone, at = now, x = sx, y = sy, action = action, trade = trade,
		dx = dx, dy = dy, speed = speed, reach = 95, resolve_until = now + H.get_ping() + 0.32,
		end_at = now + H.get_ping() + dist / math.max(1, speed) + 0.35,
	}
	if not plan.stone then
		c.exclude = {}
		for i = 1, state.stones.n do
			local s = state.stones.list[i]
			if s.ent then c.exclude[s.ent] = true end
		end
	end
	state.combo.chain = c
	return c
end

function H.chain_stone(me, target, now, trade)
	local c = state.combo.chain
	if not c or c.trade ~= trade then return end
	if c.target ~= target or c.at > now or c.end_at < now or not Entity.IsEntity(target) or Entity.IsDormant(target) then
		state.combo.chain = nil
		return
	end
	if not c.ent and now <= c.resolve_until then return c end
	for i = 1, state.stones.n do
		local s = state.stones.list[i]
		if s.ent == c.ent and s.ent and Entity.IsEntity(s.ent) and Entity.IsAlive(s.ent) then
			local x, y = s.x - c.x, s.y - c.y
			local along = x * c.dx + y * c.dy
			if math.abs(x*c.dy - y*c.dx) > 135 or along < -80 then break end
			if along > 20 then c.moved = true end
			if not c.moved and now > c.resolve_until + 0.1 then break end
			local mx, my = H.get_xyz(me)
			if not mx then break end
			local d = H.dist2d_xy(mx, my, s.x, s.y)
			if c.action == "Q" and d > H.get_e_spec(me, state.ab.e).stone_range then break end
			if c.action == "E" then c.ready_q = c.moved and d <= H.get_q_spec(me, state.ab.q).search_aoe - 12 end
			return c, s
		end
	end
	state.combo.chain = nil
end

local function mark_drop_retry(plan, now)
	local pend = state.stones.pending
	if plan.need_stone and pend and pend.at == now then
		pend.retry = true
		pend.expire_at = math.max(pend.expire_at, now + H.get_ping() + 0.12)
	end
end

local function awaiting_drop(now)
	local pend = state.stones.pending
	return pend and pend.retry and now >= pend.at and now < pend.expire_at
end

function H.execute_q_plan(me, target, plan, tz, now, trace_act, reserve, trade)
	if not plan or not plan.ok or (trade and (not plan.stone or plan.is_pending)) then return false end
	if plan.need_stone and not H.place_stone(me, plan.stone_x, plan.stone_y, tz, now, reserve, false) then return false end
	local ok = H.order_cast_pos(me, state.ab.q, plan.aim_x, plan.aim_y, tz, plan.need_stone == true)
	if not ok then
		H.trace(trace_act, NPC.GetUnitName(target), "SKIP", "q_order_failed", now)
		mark_drop_retry(plan, now)
		return plan.need_stone == true, false
	end
	if trace_act == "combo_q_rock" then
		state.combo.q_rock_until = now + (plan.need_stone and 0.48 or 0.32) + H.get_ping()
	end
	if H.hud_plan then H.hud_plan("Q", target, plan.aim_x, plan.aim_y, now, plan.stone, nil, "stone", nil, plan) end
	if trade or (cfg.stone_chain and cfg.single_stone_eco) then H.remember_stone(me, target, "Q", plan, now, trade) end
	H.trace(trace_act, NPC.GetUnitName(target), "CAST", plan.need_stone and "drop_q" or "reuse_q", now)
	return true, true
end

function H.execute_e_plan(me, plan, tz, now, trace_act, tname, trade)
	if not plan or not plan.ok or (trade and (not plan.stone or plan.is_pending)) then return false end
	if plan.need_stone and not H.place_stone(me, plan.stone_x, plan.stone_y, tz, now, H.offense_reserve(), false) then return false end
	local ok = H.order_cast_pos(me, state.ab.e, plan.stone_x, plan.stone_y, tz, plan.need_stone == true)
	if not ok then
		H.trace(trace_act, tname, "SKIP", "e_order_failed", now)
		mark_drop_retry(plan, now)
		return plan.need_stone == true, false
	end
	if trace_act:sub(1, 6) == "combo_" or trace_act == "insec_e_after" then
		state.combo.e_sent_at = now
		state.combo.e_sent_until = now + H.get_e_spec(me, state.ab.e).cast_point + H.get_ping() + (plan.need_stone and 0.30 or 0.17)
	end
	if trade or (cfg.stone_chain and cfg.single_stone_eco and plan.target == state.combo.target and trace_act:sub(1, 6) == "combo_") then
		H.remember_stone(me, plan.target, "E", plan, now, trade)
	end
	H.trace(trace_act, tname, "CAST", plan.need_stone and "drop_e" or "reuse_e", now)
	return true, true
end

function H.combo_r_coverage(me, target, now)
	local mx, my = H.get_xyz(me)
	local r = state.ab.r
	if not mx or not r then return 0 end
	local cp = Ability.GetCastPoint and Ability.GetCastPoint(r, true) or 0.20
	if not cp or cp <= 0 then cp = 0.20 end
	local ping = H.get_ping()
	local lead = cp + ping
	local radius = H.ab_val(r, "cast_radius", 350) - 5
	local own = state.motion
	if own and own.me == me and own.at == now and own.vx and NPC.IsRunning and NPC.IsRunning(me) then
		mx, my = mx + own.vx * ping, my + own.vy * ping
	end
	local targets, count, actual, main_in = H.heroes(), 0, nil, false
	local team = Entity.GetTeamNum(me)
	for i = 1, #targets do
		local e = targets[i]
		if H.is_valid_enemy_hero(e, team) then
			local x, y = H.get_xyz(e)
			if x and H.dist2d_xy(mx, my, x, y) <= radius + 1000 * lead then
				local cc = H.get_unit_cc_rem(e, now)
				local useful = cc.invuln_rem <= lead and (not cfg.mag_skip_bkb or cc.bkb_rem <= lead)
					and not H.avoid_return(me, e) and H.get_mag_rem(e, now) <= 1.5 + lead
				if useful or e == target then
					local px, py = H.predict_pos(e, lead, now)
					if px and H.dist2d_xy(mx, my, px, py) <= radius then
						if e == target then main_in = true end
						if useful then
							count = count + 1
							if not actual or e == target then actual = e end
						end
					end
				end
			end
		end
	end
	return count, actual, lead, mx, my, main_in
end

function H.try_combo_r(me, target, now, min_targets)
	local n, actual, lead, x, y, main_in = H.combo_r_coverage(me, target, now)
	if n < min_targets then return false end
	if not main_in then
		H.trace("combo_r", NPC.GetUnitName(target), "SKIP", "focus_outside", now)
		return false
	end
	if not H.order_cast_no_target(me, state.ab.r, now, false) then return false end
	H.track_combo_wait(now, now + lead + 0.04, now + 0.08)
	if H.hud_plan then H.hud_plan("R", actual, x, y, now, nil, n) end
	H.trace("combo_r", NPC.GetUnitName(actual), "CAST", actual == target and "magnetize" or "nearby", now)
	return true
end

function H.entry_allies(me, target, plan, now)
	local team, heroes = Entity.GetTeamNum(me), H.heroes()
	local support, danger = 0, 0
	local tx, ty = plan.target_x or plan.aim_x, plan.target_y or plan.aim_y
	local mx, my = H.get_xyz(me)
	local miss_x = mx + plan.dir_x * plan.max_dist
	local miss_y = my + plan.dir_y * plan.max_dist
	for i = 1, #heroes do
		local v = heroes[i]
		if v ~= me and v ~= target and v and Entity.IsEntity(v) and Entity.IsAlive(v) and not Entity.IsDormant(v) and not NPC.IsIllusion(v) then
			local x, y = H.predict_pos(v, plan.t_hit, now)
			if x then
				local d = H.dist2d_xy(tx, ty, x, y)
				if Entity.GetTeamNum(v) == team then
					if d <= math.max(500, (NPC.GetAttackRange(v) or 150) + 230)
						and H.get_unit_cc_rem(v, now).hard_cc_rem < plan.t_hit + 0.35 and H.get_hp_pct(v) >= 0.2 then
						support = support + 1
					end
				elseif d < 650 or H.dist2d_xy(miss_x, miss_y, x, y) < 500 then
					danger = danger + 1
				end
			end
		end
	end
	local under_tower = false
	if Towers and type(Towers.GetAll) == "function" then
		local towers = Towers.GetAll() or {}
		for i = 1, #towers do
			local tower = towers[i]
			if Entity.IsEntity(tower) and Entity.IsAlive(tower) and Entity.GetTeamNum(tower) ~= team and not Entity.IsDormant(tower) then
				local x, y = H.get_xyz(tower)
				local radius = math.max(700, NPC.GetAttackRange(tower) or 0)
				if x and (H.dist2d_xy(x, y, tx, ty) < radius or H.dist2d_xy(x, y, miss_x, miss_y) < radius) then
					under_tower = true
					break
				end
			end
		end
	end
	return support, danger, under_tower
end

function H.roll_finishes(me, target, lead)
	if not NPC.GetBarriers or not NPC.GetHealthRegen or not NPC.GetMagicalArmorDamageMultiplier or not NPC.IsKillable then return false end
	if not NPC.IsKillable(target) or H.is_debuff_immune(target) or (NPC.HasAegis and NPC.HasAegis(target)) then return false end
	if NPC.HasModifier(target, "modifier_abaddon_borrowed_time")
		or NPC.HasModifier(target, "modifier_dazzle_shallow_grave")
		or NPC.HasModifier(target, "modifier_oracle_false_promise_timer")
		or NPC.HasModifier(target, "modifier_troll_warlord_battle_trance")
		or NPC.HasModifier(target, "modifier_ursa_enrage")
		or NPC.HasModifier(target, "modifier_skeleton_king_reincarnation_scepter_active")
		or (NPC.HasModifier(target, "modifier_medusa_mana_shield") and NPC.GetMana and (NPC.GetMana(target) or 0) > 10) then
		return false
	end
	local reinc = NPC.GetAbility and NPC.GetAbility(target, "skeleton_king_reincarnation")
	if reinc and Entity.IsAbility(reinc) and Ability.GetLevel(reinc) > 0
		and (not Ability.GetCooldown or (Ability.GetCooldown(reinc) or 0) <= 0)
		and (not NPC.GetMana or (NPC.GetMana(target) or 0) >= H.ability_mana(reinc, 160)) then
		return false
	end
	local base = H.ab_val(state.ab.w, "damage", 0)
	local pct = H.ab_val(state.ab.w, "damage_str", 0)
	if pct > 0 and Hero and Hero.GetStrengthTotal then
		local str = Hero.GetStrengthTotal(me)
		if type(str) == "number" and str > 0 then base = base + str * pct * 0.01 end
	end
	local hp = Entity.GetHealth(target)
	if not hp or hp <= 0 or hp >= base then return false end
	local resist = NPC.GetMagicalArmorDamageMultiplier(target)
	if not resist or resist <= 0 or hp >= base * math.min(1, resist) then return false end
	local bars = NPC.GetBarriers(target)
	if not bars then return false end
	local shield = (bars.magic and bars.magic.current or 0) + (bars.all and bars.all.current or 0)
	local regen = math.max(0, NPC.GetHealthRegen(target) or 0)
	local amp = NPC.GetBaseSpellAmp and NPC.GetBaseSpellAmp(me) or 0
	if amp < -1 or amp > 1 then return false end
	return hp + shield + lead * regen < base * math.min(1, resist) * math.min(1, 1 + amp)
end

function H.commit_risk(me, support, danger, tower, can_follow, spare)
	local hp = H.get_hp_pct(me)
	local unsupported = support == 0
	return 30 * math.max(0, danger - support) + (tower and 52 or 0)
		+ (unsupported and tower and 20 or 0)
		+ (unsupported and not can_follow and 46 or 0) + (hp < 0.30 and 32 or 0)
		+ (unsupported and hp < 0.16 and 42 or 0)
		+ (spare == 0 and 12 or 0)
end

local function conserve_entry(me, support, danger, tower, can_follow, spare)
	if cfg.play_style == 2 then
		return tower or danger > support or (support == 0 and
			(not can_follow or H.get_hp_pct(me) < 0.55 or spare < H.offense_reserve()))
	end
	return cfg.play_style == 1 and support == 0 and (tower or danger >= 2 or H.get_hp_pct(me) < 0.30)
end

function H.adaptive_blink(me, target, cc, mana, reserve, now, mx, my, bx, by)
	if cc.is_bkb or H.is_silenced(me) or not GridNav or not GridNav.IsTraversable then return false end
	local dx, dy, d = H.unit_dir(bx - mx, by - my)
	local plan = { dir_x = dx, dir_y = dy, max_dist = d, aim_x = bx, aim_y = by, t_hit = H.get_ping() + 0.07 }
	local support, danger, tower = H.entry_allies(me, target, plan, now)
	local ab = state.ab
	local spare = H.get_stone_charges(me)
	local rock = spare > reserve or H.find_stone_near(bx, by, 160, false, now)
	local can_follow = H.is_ab_enabled(K.AB_R) and H.is_ability_ready(ab.r, mana) and mana >= H.ability_mana(ab.r, 100)
		or rock and H.is_ab_enabled(K.AB_Q) and H.is_ability_ready(ab.q, mana) and mana >= H.ability_mana(ab.q, 100)
		or rock and H.is_ab_enabled(K.AB_E) and H.is_ability_ready(ab.e, mana) and mana >= H.ability_mana(ab.e, 75)
	local risk = H.commit_risk(me, support, danger, tower, can_follow, spare)
	return not conserve_entry(me, support, danger, tower, can_follow, spare)
		and (support > 0 or can_follow) and risk <= 95 - H.entry_caution() * 0.65
end

function H.adaptive_roll(me, target, plan, cc, mana, reserve, now, urgent, close)
	if not plan.ok or (urgent and not close) then return plan end
	local ab = state.ab
	local budget = mana - H.ability_mana(ab.w, 50)
	local margin = H.entry_caution()
	local charges = H.get_stone_charges(me)
	local live_r = H.get_mag_rem(target, now)
	local can_follow = false
	if H.is_ab_enabled(K.AB_R) and H.is_ability_ready(ab.r, budget) and budget >= H.ability_mana(ab.r, 100) and live_r <= 1.5 then
		can_follow = true
	end
	local follow_stone = H.is_ab_enabled(K.AB_E) and H.is_ability_ready(ab.e, budget) and budget >= H.ability_mana(ab.e, 75)
		or H.is_ab_enabled(K.AB_Q) and H.is_ability_ready(ab.q, budget) and budget >= H.ability_mana(ab.q, 100)
	if not close and not plan.fixed and plan.use_rock and not plan.existing_rock and charges <= reserve + 1 and (live_r > 0 or follow_stone) then
		local plain = H.predict_roll_aim(me, target, now, false, reserve)
		if plain.ok and (live_r > 0 or cc.hard_cc_rem >= plain.t_hit or (not K.ESCAPE_HEROES[NPC.GetUnitName(target)] and plain.t_hit <= plan.t_hit + 0.20)) then
			plan = plain
		end
	end
	local spare = charges - ((plan.use_rock and not plan.existing_rock) and 1 or 0)
	if follow_stone and spare > reserve then can_follow = true end
	local support, danger, tower = H.entry_allies(me, target, plan, now)
	local unsupported = support == 0
	local risk = H.commit_risk(me, support, danger, tower, can_follow, spare)
	local hold = cfg.chain_cc and (cc.hard_unknown or cc.hard_cc_rem > plan.t_hit + 0.18)
	local rejected = conserve_entry(me, support, danger, tower, can_follow, spare)
		or risk > (95 - margin * 0.65) or (unsupported and (close and tower or H.get_hp_pct(me) < 0.16))
		or (unsupported and budget < 75 and (not can_follow or margin >= 35) and plan.dist > 390)
	if rejected and not close and not tower and danger <= support and not hold and budget >= 0
		and H.roll_finishes(me, target, plan.t_hit) then return plan end
	if hold or rejected or budget < 0 then
		plan.ok, plan.why = false, hold and "wait_chain_cc" or (budget < 75 and "mana" or "risk")
		plan.wait = hold or risk >= 60 or unsupported
	end
	return plan
end

function H.combo_roll_plan(me, target, now, reserve, cc, mana, adaptive, urgent)
	if H.pending_control(target, now, true) then return { ok = false, wait = true, why = "wait_chain_cc" } end
	local plan = H.predict_roll_aim(me, target, now, true, reserve)
	if adaptive then return H.adaptive_roll(me, target, plan, cc, mana, reserve, now, urgent) end
	if plan.ok and cfg.chain_cc and not urgent and (cc.hard_unknown or cc.hard_cc_rem > plan.t_hit + 0.18) then
		plan.ok, plan.wait, plan.why = false, true, "wait_chain_cc"
	end
	return plan
end

function H.e_overlaps(cc, travel)
	return cfg.chain_cc and (cc.hard_unknown or cc.silence_unknown or cc.silence_rem > travel + 0.08)
end

function H.combat_pull(me, target, now, cc, reserve, stone)
	if H.pending_control(target, now) then return { ok = false, wait = true, why = "wait_chain_cc" } end
	local plan = H.calc_e_pull_plan(me, target, now, cc.hard_cc_rem, reserve, stone)
	if plan.ok and H.e_overlaps(cc, plan.travel_t or 0) then
		plan.ok, plan.wait, plan.why = false, true, "wait_chain_cc"
	end
	return plan
end

function H.combo_source(me, target, cc, e_spec, reserve, now, only_override)
	local chain, s = H.chain_stone(me, target, now, nil)
	local controlled = cc.hard_cc_rem >= 0.4 or cc.silence_rem >= 0.5
	local saver = controlled and H.find_cross_silence_saver(me, target, e_spec.stone_range, now) or nil
	local best, source, score
	local main_rem = cfg.shared_silence and H.get_mag_rem(target, now) or 0
	local function consider(v, priority, shared)
		local ec = H.get_unit_cc_rem(v, now)
		if ec.is_bkb or ec.is_invuln or ec.silence_rem > 0.35 or H.avoid_return(me, v) then return end
		local ep
		if v == target and chain and chain.action == "Q" and s and chain.moved then
			ep = H.combat_pull(me, v, now, ec, reserve, s.ent)
		end
		if not ep or (not ep.ok and not ep.wait) then ep = H.combat_pull(me, v, now, ec, reserve) end
		if not ep.ok or (chain and chain.from_trade and ep.need_stone) then return end
		local t = ep.travel_t or 0
		if shared and math.min(main_rem, H.get_mag_rem(v, now)) <= t + 0.1 then return end
		if shared and cfg.chain_cc and (cc.hard_cc_rem > t + 0.12 or H.e_overlaps(cc, t)) then return end
		if ep.is_pending and cfg.stone_chain then return end
		local value = priority - t - (ep.need_stone and 0.17 or 0)
		if not best or value > score then
			best, source, score = ep, v, value
		end
	end
	if saver then consider(saver, 3, false) end
	if only_override and not saver then return end
	if not only_override then
		consider(target, 1, false)
		if main_rem > 0.12 and not cc.is_bkb and cc.silence_rem <= 0.35 then
			local team, heroes = Entity.GetTeamNum(me), H.heroes()
			for i = 1, #heroes do
				local v = heroes[i]
				if v ~= target and v ~= saver and H.is_valid_enemy_hero(v, team) and H.get_mag_rem(v, now) > 0.12 then
					consider(v, 0.95, true)
				end
			end
		end
	end
	return best, source
end

function H.try_combo_silence(me, target, cc, e_spec, reserve, now, only_override)
	local ep, source = H.combo_source(me, target, cc, e_spec, reserve, now, only_override)
	if not ep then return false end
	local _, _, z = H.get_xyz(source)
	local act = source == target and "combo_e" or (K.SAVER_HEROES[NPC.GetUnitName(source)] and "combo_e_saver" or "combo_e_shared")
	local acted, sent = H.execute_e_plan(me, ep, z, now, act, NPC.GetUnitName(source))
	if not acted then return false end
	if sent then
		H.track_combo_wait(now, now + e_spec.cast_point + H.get_ping() + (ep.need_stone and 0.08 or 0.04), now + 0.08)
	else
		state.combo.next_order_at = now + 0.025
	end
	return true
end

function H.reserve_ally_e(me, now)
	local team, heroes = Entity.GetTeamNum(me), H.heroes()
	local mx, my = H.get_xyz(me)
	local reach = H.get_e_spec(me, state.ab.e).ally_range
	for i = 1, #heroes do
		local ally = heroes[i]
		if ally and ally ~= me and Entity.IsEntity(ally) and Entity.IsAlive(ally) and Entity.GetTeamNum(ally) == team and not Entity.IsDormant(ally) and not NPC.IsIllusion(ally) then
			local ax, ay = H.get_xyz(ally)
			if mx and ax and H.dist2d_xy(mx, my, ax, ay) <= reach + 100 and H.get_ally_danger(ally, team, now) > 0 then return true end
		end
	end
	return false
end

function H.trade_wave(me, ax, ay)
	if not NPCs or not NPCs.InRadius then return false end
	local mx, my, mz = H.get_xyz(me)
	local team = Entity.GetTeamNum(me)
	local q = H.get_q_spec(me, state.ab.q)
	local dx, dy = H.unit_dir(ax - mx, ay - my)
	local list = NPCs.InRadius(Vector(mx, my, mz), q.rock_dist, team, Enum.TeamType.TEAM_BOTH, false, false) or {}
	for i = 1, #list do
		local u = list[i]
		if u and Entity.IsEntity(u) and Entity.IsAlive(u) and Entity.GetTeamNum(u) ~= team and NPC.IsCreep(u)
			and (not NPC.IsLaneCreep or NPC.IsLaneCreep(u)) then
			local x, y = H.get_xyz(u)
			if x and H.point_to_seg_dist(x, y, mx, my, mx + dx*q.rock_dist, my + dy*q.rock_dist) <= q.radius then return true end
		end
	end
	return false
end

function H.maybe_creep_hint(me, target, cc, now, reserve)
	local old = state.creep_hint
	if old and (old.target ~= target or not Entity.IsEntity(old.ent) or not Entity.IsAlive(old.ent)) then state.creep_hint = nil end
	if not cfg.creep_hint or not cfg.draw_enable or cfg.hud_detail ~= 2 then state.creep_hint = nil return end
	if cc.is_bkb or cc.is_invuln or cc.silence_rem > 0.25 or cc.hard_cc_rem > 0.20 then return end
	if H.get_stone_charges(me) > reserve or not NPCs or not NPCs.InRadius or not NPC.IsLaneCreep then return end
	if not K.ESCAPE_HEROES[NPC.GetUnitName(target)] and not H.is_self_channelling(target) then return end
	if state.creep_hint_at and now >= state.creep_hint_at and now - state.creep_hint_at < 0.15 then return end
	state.creep_hint_at, state.creep_hint = now, nil
	if H.reserve_ally_e(me, now) then return end
	local mx, my, mz = H.get_xyz(me)
	local tx, ty = H.get_xyz(target)
	if not mx or not tx then return end
	local team = Entity.GetTeamNum(me)
	local candidates = NPCs.InRadius(Vector(mx, my, mz), 1100, team, Enum.TeamType.TEAM_BOTH, false, false) or {}
	for i = 1, #candidates do
		local u = candidates[i]
		if u and Entity.IsEntity(u) and Entity.IsAlive(u) and not Entity.IsDormant(u) and not Entity.IsHero(u)
			and Entity.GetTeamNum(u) == team and NPC.IsLaneCreep(u) and not NPC.HasModifier(u, "modifier_dominated")
			and Entity.GetOwner and not Entity.GetOwner(u) and H.get_hp_pct(u) > 0.60 and not NPC.IsAttacking(u) then
			local x, y = H.get_xyz(u)
			if x then
				local dist, proj = H.point_to_seg_dist(tx, ty, mx, my, x, y)
				if dist <= H.get_hull(target) and proj > 0 and proj < 1 then
					state.creep_hint = { ent = u, target = target, at = now, x = x, y = y }
					return
				end
			end
		end
	end
end

function H.trade_pick_stone(trade, now)
	if now > trade.until_at then return nil, false end
	for i = 1, state.stones.n do
		local s = state.stones.list[i]
		if s.ent and not trade.exclude[s.ent] and H.dist2d_xy(s.x, s.y, trade.x, trade.y) <= 75 then
			return s.ent, true
		end
	end
	return nil, true
end

function H.trade_budget(ab, cc, mana, spent)
	local budget = mana - H.ability_mana(ab.w, 50)
	if spent then budget = math.min(budget, spent) end
	local qc, ec = H.ability_mana(ab.q, 100), H.ability_mana(ab.e, 75)
	local can_q = budget >= qc and H.is_ab_enabled(K.AB_Q) and H.is_ability_ready(ab.q, mana)
	local can_e = cfg.trade_return ~= false and budget >= ec and H.is_ab_enabled(K.AB_E)
		and H.is_ability_ready(ab.e, mana) and cc.silence_rem <= 0.25
	return can_q, can_e, budget, qc, ec
end

function H.trade_prefers_e(me, target, now, can_q, can_e)
	return can_e and (K.ESCAPE_HEROES[NPC.GetUnitName(target)] or not can_q) and not H.reserve_ally_e(me, now)
end

do
	local function landing_safe(me, target, ally, tx, ty, tz, x, y, now)
		local score = H.score_kick_spot(me, target, ally, tx, ty, x, y)
		return score and score >= 0 and H.insec_floor(x, y, tz) and not H.entry_blocked(me, x, y, true, now)
	end

	local function tower_plan(me, target, distance, tx, ty, tz, now, locked)
		local tower, x, y, d = H.find_nearest_ally_tower(tx, ty, Entity.GetTeamNum(me))
		if not tower or (locked and tower ~= locked) or Entity.IsDormant(tower) or (NPC.IsTower and not NPC.IsTower(tower)) then return end
		local radius = math.max(700, NPC.GetAttackRange(tower) or 0)
		local gap = math.abs(d - distance)
		if d <= radius or gap > radius - 120 or d - gap < 300 then return end
		local ux, uy = H.unit_dir(x - tx, y - ty)
		local lx, ly = tx + ux * distance, ty + uy * distance
		if not landing_safe(me, target, nil, tx, ty, tz, lx, ly, now) then return end
		return { tower = tower, label = "tower", start_distance = d, distance = gap, x = lx, y = ly, land_x = lx, land_y = ly, dir_x = ux, dir_y = uy }
	end

	local function can_receive(ally, now)
		local cc = H.get_unit_cc_rem(ally, now)
		if H.get_hp_pct(ally) < 0.30 or cc.is_invuln or cc.hard_unknown or cc.hard_cc_rem > 0.5
			or H.is_disarmed(ally) or H.is_self_channelling(ally) then return end
		local reach = (NPC.GetAttackRange(ally) or 150) + 0.001
		if cc.is_immobile or cc.root_rem > 0 or H.is_rooted(ally) or H.has_state_safe(ally, "MODIFIER_STATE_TETHERED") then return reach, reach end
		local speed = NPC.GetMoveSpeed and NPC.GetMoveSpeed(ally) or 300
		return reach, reach + math.min(450, math.max(0, speed) * 1.5)
	end

	local function valid_teammate(a, me, team)
		return a and a ~= me and Entity.IsEntity(a) and Entity.IsHero(a) and Entity.IsAlive(a)
			and not Entity.IsDormant(a) and Entity.GetTeamNum(a) == team and not NPC.IsIllusion(a)
			and not (NPC.IsMeepoClone and NPC.IsMeepoClone(a))
	end

	function H.fight_context(me, target, now)
		local cached = state.frame_in_update and state.frame_fight
		if cached and cached.me == me and cached.target == target and cached.at == now then return cached end
		local ctx = { me = me, target = target, at = now, allies = 0, enemies = 0 }
		local tx, ty = H.get_xyz(target)
		if not tx then return ctx end
		local team, heroes = Entity.GetTeamNum(me), H.heroes()
		for i = 1, #heroes do
			local a = heroes[i]
			if valid_teammate(a, me, team) then
				local ax, ay = H.get_xyz(a)
				local d = ax and H.dist2d_xy(tx, ty, ax, ay)
				if d and d <= math.max(900, (NPC.GetAttackRange(a) or 150) + 450) then
					local reach, limit = can_receive(a, now)
					if reach then
						if d <= limit or (limit > reach and d <= 900) then
							ctx.allies = ctx.allies + 1
							local quality = d <= reach and 3 or d <= limit and 2 or 1
							if not ctx.quality or quality > ctx.quality or (quality == ctx.quality and d < ctx.d) then
								ctx.quality, ctx.ally, ctx.d = quality, a, d
							end
						end
						if d <= reach then
							ctx.reason, ctx.in_range = "ally_in_range", true
						elseif d <= limit and not ctx.reason then
							ctx.reason = "ally_close"
						end
					end
				end
			elseif a ~= me and a ~= target and H.is_valid_enemy_hero(a, team) then
				local x, y = H.get_xyz(a)
				if x and H.dist2d_xy(tx, ty, x, y) <= 850 then ctx.enemies = ctx.enemies + 1 end
			end
		end
		if not ctx.reason and ctx.allies > 0 and (ctx.allies > 1 or ctx.enemies > 0) then ctx.reason = "teamfight" end
		if state.frame_in_update then state.frame_fight = ctx end
		return ctx
	end

	local function ally_plan(me, target, spec, tx, ty, tz, now, allow_long, locked)
		local team, heroes = Entity.GetTeamNum(me), H.heroes()
		local priority = cfg.insec_ally_prio or 0
		local best, score, why = nil, -math.huge, priority == 3 and "no_selection" or "no_ally"
		local nearest, near_d
		for i = 1, #heroes do
			local a = heroes[i]
			if a and a ~= me and (not locked or locked.ally == a) and (priority ~= 3 or state.insec.selected_ally == a)
				and valid_teammate(a, me, team) then
				local ax, ay = H.get_xyz(a)
				local d = ax and H.dist2d_xy(tx, ty, ax, ay)
				if d and (not near_d or d < near_d) then nearest, near_d = a, d end
				why = "ally_range"
				local max_dist = allow_long and spec.rock_dist or spec.unit_dist
				if d and d <= max_dist + (NPC.GetAttackRange(a) or 150) + 450.001 then
					local reach, limit = can_receive(a, now)
					why = "ally_unavailable"
					if reach and d > reach + 65 then
						local short = math.abs(d - spec.unit_dist)
						local far = math.abs(d - spec.rock_dist)
						local long_first = allow_long and (locked ~= nil or (far + 15 < short and short > limit))
						for j = 1, (allow_long and not locked) and 2 or 1 do
							local long = (j == 1 and long_first) or (j == 2 and not long_first)
							local distance = long and spec.rock_dist or spec.unit_dist
							local gap = long and far or short
							why = "ally_range"
							if gap <= limit and d - gap >= 200 and (not long or locked or far < short) then
								why = "unsafe_landing"
								local dest = H.calc_insec_destination(me, target, distance, now, true, a)
								if dest and dest.distance <= limit and d - dest.distance >= 200
									and landing_safe(me, target, a, tx, ty, tz, dest.x, dest.y, now) then
									local rank
									if priority == 2 then rank = -d
									elseif priority == 1 then rank = H.get_ally_dps(a) - d*0.02
									else rank = H.score_insec_ally(a, target, distance, heroes, team, now) - 0.15*dest.distance - (long and 90 or 0) end
									dest.long, dest.limit = long, limit
									if rank > score then best, score = dest, rank end
									break
								end
							end
						end
					end
				end
			end
		end
		return best, not best and why or nil, nearest, near_d
	end

	function H.can_auto_f(me, mana)
		local f, q = state.ab.f, state.ab.q
		if not cfg.insec_use_aghs then return false, "kidnap_off" end
		if not f or not Entity.IsAbility(f) then return false, "f_missing" end
		if Ability.IsHidden and Ability.IsHidden(f) then return false, "f_hidden" end
		if not H.has_scepter(me) then return false, "no_scepter" end
		if mana < H.ability_mana(q, 100) + H.ability_mana(f, 150) then return false, "f_mana" end
		if not H.is_ability_ready(f, mana) or H.is_ab_in_phase(f) then return false, "f_unavailable" end
		return true, "ready"
	end

	function H.auto_destination(me, target, spec, now, allow_long, locked)
		local tx, ty, tz = H.get_xyz(target)
		if not tx then return nil, "fog" end
		local mode = cfg.insec_vector or 0
		if mode == 3 or (locked and locked.mode ~= mode) then return nil, "direction_changed" end
		if mode ~= 2 then
			local ctx = H.fight_context(me, target, now)
			if ctx.in_range or (mode == 0 and ctx.reason) then
				return nil, ctx.reason, ctx.ally, ctx.d
			end
			local ally, why, nearest, d = ally_plan(me, target, spec, tx, ty, tz, now, allow_long, locked)
			if ally or mode == 1 or locked or ctx.allies > 0 or cfg.insec_ally_prio == 3 then return ally, why, nearest, d end
			local short = tower_plan(me, target, spec.unit_dist, tx, ty, tz, now)
			if short then return short end
			return nil, why, nearest, d
		end
		if not locked then
			local short = tower_plan(me, target, spec.unit_dist, tx, ty, tz, now)
			if short then return short end
		end
		if allow_long and (not locked or locked.tower) then
			local long = tower_plan(me, target, spec.rock_dist, tx, ty, tz, now, locked and locked.tower)
			if long then long.long = true return long end
		end
		return nil, "no_tower"
	end

	local function short_step(me, target, dest, mx, my, tx, ty, tz, now, approach)
		local ins = state.insec
		if H.is_rooted(me) or H.has_state_safe(me, "MODIFIER_STATE_TETHERED") then return false end
		local x, y = tx - dest.dir_x*100, ty - dest.dir_y*100
		if approach then
			local dx, dy = H.unit_dir(mx - tx, my - ty)
			x, y = tx + dx*125, ty + dy*125
		end
		local dist = H.dist2d_xy(mx, my, x, y)
		if dist > 235 or dist < 24 or H.entry_blocked(me, x, y, false, now) or not H.insec_floor(x, y, tz) then return false end
		if not ins.align or ins.align.target ~= target then ins.align = { target = target, until_at = now + 0.55 + H.get_ping() } end
		if now >= ins.align.until_at then return false end
		if H.order_move_pos(me, x, y, tz) then
			state.combo.next_order_at, ins.next_order_at = now + 0.065, now + 0.065
			H.trace("auto_kick", NPC.GetUnitName(dest.ally or target), "OBS", approach and "approach" or "align_for_q", now)
			return true
		end
		return false
	end

	function H.prepare_kick(me, target, dest, spec, now, manual)
		local kick = H.calc_q_unit_kick(me, target, dest.x, dest.y, now)
		if not kick.ok then return end
		local tx, ty, tz = H.get_xyz(target)
		local length = dest.long and spec.rock_dist or spec.unit_dist
		if kick.mode == "ground" then
			local aim = math.max(1200, spec.unit_dist*2)
			kick.cast_x, kick.cast_y = tx + dest.dir_x*aim, ty + dest.dir_y*aim
			if H.find_stone_near(kick.cast_x, kick.cast_y, spec.search_aoe, true, now) then
				kick.cast_x, kick.cast_y = tx + dest.dir_x*900, ty + dest.dir_y*900
				if H.find_stone_near(kick.cast_x, kick.cast_y, spec.search_aoe, true, now) then return end
			end
		else
			if H.is_linkens_protected(target) or H.is_spell_reflect_active(target) then return end
			local mx, my = H.get_xyz(me)
			local ux, uy = H.unit_dir(tx - mx, ty - my)
			local x, y = tx + ux*length, ty + uy*length
			local gap = dest.distance
			if not manual or cfg.insec_vector ~= 3 then
				if not landing_safe(me, target, dest.ally, tx, ty, tz, x, y, now) then return end
				local a = dest.ally or dest.tower
				if a then
					local ax, ay = H.get_xyz(a)
					if not ax then return end
					gap = H.dist2d_xy(ax, ay, x, y)
					local reach = NPC.GetAttackRange(a) or 150
					local limit = dest.ally and math.min(dest.limit or math.huge, math.max(reach + 160, dest.distance + 60)) or math.max(700, reach) - 120
					if gap > limit or dest.start_distance - gap < (dest.ally and 200 or 300) then return end
				elseif H.dist2d_xy(x, y, dest.x, dest.y) > 250 then return end
			end
			dest.x, dest.y, dest.land_x, dest.land_y, dest.dir_x, dest.dir_y, dest.distance = x, y, x, y, ux, uy, gap
		end
		return kick
	end

	function H.auto_tower_kick(me, target, now, mana, dist)
		if cfg.insec_vector == 1 or cfg.insec_vector == 3 then return end
		local q = state.ab.q
		if not H.is_ab_enabled(K.AB_Q) or not H.is_ability_ready(q, mana) or mana < H.ability_mana(q, 100) then return end
		local spec = H.get_q_spec(me, q)
		if dist > spec.search_aoe or H.is_target_in_ally_cc(target) or H.is_petrified(target)
			or H.is_linkens_protected(target) or H.is_spell_reflect_active(target) then return end
		local mx, my = H.get_xyz(me)
		local px, py = H.predict_pos(target, H.get_ping() + 0.05, now)
		if not px or H.dist2d_xy(mx, my, px, py) > spec.search_aoe then return end
		local dest = H.auto_destination(me, target, spec, now, H.can_auto_f(me, mana) == true)
		if not dest or not dest.tower or dest.long then return end
		local kick = H.prepare_kick(me, target, dest, spec, now)
		if kick and kick.mode == "ground" then return dest, kick end
	end

	local function begin_auto(target, dest, now)
		local ins = state.insec
		if state.auto_action ~= "INSEC" then
			state.auto_action, state.auto_target, state.active_mode, state.was_in_combo = "INSEC", target, "INSEC", false
			state.combo.chain, state.orders.last_attack = nil, nil
			local a = state.hud.attempt
			if a and a.mode == "COMBO" then a.mode, a.creep = "INSEC", nil end
		end
		ins.target, ins.auto_used, ins.align = target, true, nil
		H.record_insec_destination(target, dest, now, dest.long == true, false)
	end

	local function permissions()
		local f = state.ab.f
		local cd = f and Entity.IsAbility(f) and Ability.GetCooldown and Ability.GetCooldown(f) or -1
		return string.format(" kidnap=%d stone_f=%d combo_q=%d f_cd=%.2f vector=%d prio=%d", cfg.insec_use_aghs and 1 or 0,
			H.is_ab_enabled(K.AB_F) and 1 or 0, H.is_ab_enabled(K.AB_Q) and 1 or 0, cd, cfg.insec_vector or 0, cfg.insec_ally_prio or 0)
	end

	local function metrics(dest, dist, spec)
		if not cfg.debug_trace then return end
		return string.format(" es_range=%.0f receiver=%s start=%.0f gap=%.0f q=%.0f fq=%.0f", dist,
			dest.ally and NPC.GetUnitName(dest.ally) or dest.label, dest.start_distance, dest.distance, spec.unit_dist, spec.rock_dist) .. permissions()
	end

	function H.send_auto_kick(me, target, dest, kick, tz, now)
		local ins, q = state.insec, state.ab.q
		local sent
		if kick.mode == "unit" then
			sent = H.order_cast_target(me, q, target, false)
		else
			sent = H.order_cast_pos(me, q, kick.cast_x, kick.cast_y, tz, false)
		end
		if not sent then return false end
		begin_auto(target, dest, now)
		local long = dest.long == true
		ins.kidnap = nil
		ins.kicked_at, ins.kicked_target, ins.kicked_aghs = now, target, long
		ins.next_order_at = now + 0.10
		local sx, sy = H.get_xyz(target)
		local mx, my = H.get_xyz(me)
		local spec = H.get_q_spec(me, q)
		local flight = (long and spec.rock_dist or spec.unit_dist) / spec.speed
		local limit = math.max(1.65, flight + 0.72) + H.get_ping()
		ins.auto_kick = { sx = sx, sy = sy, at = now, next_at = now + 0.10, until_at = now + limit,
			x = dest.x, y = dest.y, long = long, target = target }
		if dest.ally then H.trace("auto_kick", NPC.GetUnitName(dest.ally), "OBS", "ally_destination", now) end
		H.trace(long and "insec_aghs_q" or kick.mode == "unit" and "insec_q_unit" or "insec_q_ground", NPC.GetUnitName(target),
			"CAST", dest.label, now, metrics(dest, H.dist2d_xy(mx, my, sx, sy), spec))
		return true
	end

	function H.fail_auto_kick(target, now, why)
		local ins = state.insec
		ins.kidnap, ins.target, ins.auto_used = nil, target, true
		ins.auto_kick = { at = now, lost = true, retry_at = now + 0.10, target = target }
		H.record_insec_destination(target, nil, now, false, false)
		H.trace("auto_kick", target and Entity.IsEntity(target) and NPC.GetUnitName(target) or "none", "SKIP", why, now)
	end

	function H.advance_kidnap(me, target, now)
		local ins, ab = state.insec, state.ab
		local plan = ins.kidnap
		if not plan or plan.target ~= target or not H.is_valid_enemy_hero(target, Entity.GetTeamNum(me)) then
			return H.fail_auto_kick(target, now, "target_lost")
		end
		local stone = H.is_petrified(target)
		if now > plan.expires or (not stone and (plan.seen or now > plan.confirm_by)) then
			return H.fail_auto_kick(target, now, plan.seen and "statue_expired" or "f_unconfirmed")
		end
		if not stone then return end
		if not plan.seen then
			plan.seen = true
			H.trace("insec_aghs_f", NPC.GetUnitName(target), "OBS", "petrified", now)
		end
		if now < ins.next_order_at or now < H.max_cast_lock_until() or H.is_ab_in_phase(ab.f) or H.is_ab_in_phase(ab.q)
			or H.is_self_channelling(me) or H.is_stunned_or_hexed(me) or H.is_silenced(me) or H.is_rolling(me) then return end
		local mana = NPC.GetMana(me) or 0
		if not cfg.insec_use_aghs then return H.fail_auto_kick(target, now, "kidnap_off") end
		if not H.is_ab_enabled(K.AB_Q) then return H.fail_auto_kick(target, now, "q_off") end
		if H.avoid_return(me, target) or H.is_debuff_immune(target) or H.is_target_in_ally_cc(target)
			or H.is_linkens_protected(target) or H.is_spell_reflect_active(target) then
			return H.fail_auto_kick(target, now, "statue_protected")
		end
		if not H.is_ability_ready(ab.q, mana) or mana < H.ability_mana(ab.q, 100) then return H.fail_auto_kick(target, now, "q_unavailable") end
		local spec = H.get_q_spec(me, ab.q)
		local dest, why = H.auto_destination(me, target, spec, now, true, plan)
		if not dest then return H.fail_auto_kick(target, now, why) end
		local mx, my = H.get_xyz(me)
		local tx, ty, tz = H.get_xyz(target)
		local kick = H.prepare_kick(me, target, dest, spec, now)
		if not kick then
			if H.dist2d_xy(mx, my, tx, ty) <= spec.search_aoe + 85
				and short_step(me, target, dest, mx, my, tx, ty, tz, now, H.dist2d_xy(mx, my, tx, ty) > spec.search_aoe) then return end
			return H.fail_auto_kick(target, now, "statue_obstructed")
		end
		if not H.send_auto_kick(me, target, dest, kick, tz, now) then H.fail_auto_kick(target, now, "q_refused") end
	end

	function H.after_ally_kick(me, target, now, step)
		local ins = state.insec
		step = step or ins.auto_kick
		if awaiting_drop(now) or not step or not step.landed or step.lost or step.silenced or not cfg.insec_silence_after or now < (state.combo.e_sent_until or 0)
			or now > step.until_at + 0.30 or now < (step.silence_at or 0) or not H.is_ab_enabled(K.AB_E) then return end
		step.silence_at = now + 0.08
		local e = state.ab.e
		if not H.is_valid_enemy_hero(target, Entity.GetTeamNum(me)) or H.avoid_return(me, target)
			or H.is_target_in_ally_cc(target) or H.is_rolling(me) or H.is_silenced(me) or H.is_stunned_or_hexed(me)
			or H.is_self_channelling(me) or now < H.max_cast_lock_until() or H.is_ab_in_phase(e) or H.is_ab_in_phase(state.ab.q)
			or not H.is_ability_ready(e, NPC.GetMana(me) or 0) then return end
		if cfg.target_mode == 1 or state.auto_target ~= target then
			local chosen = H.acquire_target(me, {})
			if chosen ~= target then
				local cp = Input and Input.GetWorldCursorPos and Input.GetWorldCursorPos()
				if chosen or not step.sx or not cp or not cp.x or not cp.y or H.dist2d_xy(cp.x, cp.y, step.sx, step.sy) > 180 then return end
			end
		end
		local cc = H.get_unit_cc_rem(target, now)
		if cc.is_bkb or cc.is_invuln or H.is_petrified(target) or cc.silence_rem > 0.25 then return end
		local plan = H.combat_pull(me, target, now, cc, H.offense_reserve())
		if step.reuse and (plan.need_stone or now > step.retry_until) then return end
		if plan.ok and not plan.is_pending then
			local _, _, tz = H.get_xyz(target)
			local acted, sent = H.execute_e_plan(me, plan, tz, now, "insec_e_after", NPC.GetUnitName(target))
			if sent then
				step.silenced = true
				ins.cast_lock_until = now + H.get_e_spec(me, e).cast_point + H.get_ping() + (plan.need_stone and 0.08 or 0.04)
			elseif acted then
				step.reuse, step.retry_until = true, now + 0.45 + H.get_ping()
			end
			return acted
		end
	end

	function H.follow_kick(me, now)
		local ins = state.insec
		local step = ins.follow
		if not step then return false end
		if step.target ~= state.auto_target or now > step.until_at + 0.30 or step.silenced then
			ins.follow = nil
			return false
		end
		local acted = H.after_ally_kick(me, step.target, now, step)
		if not acted and not step.reuse then ins.follow = nil end
		return acted or (step.reuse and not step.silenced and now < step.retry_until)
	end

	function H.try_combo_kick(me, target, dist, mana, cc, now, r_ready)
		local ins, ab = state.insec, state.ab
		local mode = cfg.insec_vector or 0
		if not cfg.two_keys or state.auto_action ~= "COMBO" or ins.auto_used or mode == 3
			or (state.auto_target and state.auto_target ~= target) or cc.is_bkb or cc.is_invuln
			or H.avoid_return(me, target) or H.is_rolling(me) or H.is_ab_in_phase(ab.q)
			or now < ins.next_order_at or (state.combo.q_rock_until and now < state.combo.q_rock_until) then return false end
		if not H.is_ab_enabled(K.AB_Q) then
			if cfg.debug_trace then H.trace("auto_kick", NPC.GetUnitName(target), "SKIP", "q_off", now, permissions()) end
			return false
		end
		if not H.is_ability_ready(ab.q, mana) or mana < H.ability_mana(ab.q, 100) then return false end
		local spec = H.get_q_spec(me, ab.q)
		local can_f, f_reason = H.can_auto_f(me, mana)
		local function skip(why, a, d)
			if cfg.debug_trace then
				local details = string.format(" es_range=%.0f q=%.0f fq=%.0f f=%s", dist, spec.unit_dist, spec.rock_dist, f_reason) .. permissions()
				if a and d then details = details .. string.format(" receiver=%s start=%.0f q_gap=%.0f fq_gap=%.0f",
					NPC.GetUnitName(a), d, math.abs(d-spec.unit_dist), math.abs(d-spec.rock_dist)) end
				H.trace("auto_kick", NPC.GetUnitName(target), "SKIP", why, now, details)
			end
			return false
		end
		if dist > spec.search_aoe + 85 then return skip("out_of_range") end
		if H.is_target_in_ally_cc(target) or H.is_petrified(target) then return skip("ally_cc") end
		if H.is_linkens_protected(target) or H.is_spell_reflect_active(target) then return skip("spell_protection") end
		local mx, my = H.get_xyz(me)
		local tx, ty, tz = H.get_xyz(target)
		if not mx or not tx then return false end
		local dest, why, a, d = H.auto_destination(me, target, spec, now, can_f)
		if not dest then return skip(why, a, d) end
		local cp = dest.long and (Ability.GetCastPoint and Ability.GetCastPoint(ab.f, true) or 0.2) or 0
		local radius = dest.long and math.min(spec.search_aoe, K.F_ENEMY_RANGE + H.get_cast_bonus(me) + H.get_hull(target) - 5) or spec.search_aoe
		local px, py = H.predict_pos(target, H.get_ping() + math.max(0.05, cp), now)
		if not px or H.dist2d_xy(mx, my, px, py) > radius or dist > radius then
			local sx, sy = tx, ty
			if px and H.dist2d_xy(mx, my, px, py) > radius then sx, sy = px, py end
			if short_step(me, target, dest, mx, my, sx, sy, tz, now, true) then return true end
			return skip("out_of_range", dest.ally, dest.start_distance)
		end
		local kick = H.prepare_kick(me, target, dest, spec, now)
		if not kick then
			if short_step(me, target, dest, mx, my, tx, ty, tz, now) then return true end
			return skip("q_obstructed", dest.ally, dest.start_distance)
		end
		local cost = H.ability_mana(ab.q, 100) + (dest.long and H.ability_mana(ab.f, 150) or 0)
		if H.try_use_immediate_buffs(me, target, dist, now, mana, false, false, true, "kick_guard", cost) then
			state.combo.next_order_at = now + 0.034
			return true
		end
		if r_ready and (not ins.r_before_kick or now >= ins.r_before_kick) and mana >= cost + H.ability_mana(ab.r, 100)
			and H.try_combo_r(me, target, now, 1) then
			ins.r_before_kick = now + 0.75 + H.get_ping()
			return true
		end
		if dest.long then
			if H.order_cast_target(me, ab.f, target, false) then
				begin_auto(target, dest, now)
				local ready = now + math.max(cp, 0.05) + H.get_ping()
				ins.kidnap = { target = target, ally = dest.ally, tower = dest.tower, mode = mode,
					confirm_by = ready + 0.65, expires = ready + H.ab_val(ab.f, "duration", 2.4) - 0.1 }
				ins.next_order_at, ins.cast_lock_until = now + 0.05, now + math.max(cp, 0.05)
				H.trace("insec_aghs_f", NPC.GetUnitName(target), "CAST", dest.label, now, metrics(dest, dist, spec))
				return true
			end
		elseif H.send_auto_kick(me, target, dest, kick, tz, now) then return true end
		ins.auto_used = true
		state.combo.next_order_at = now + 0.08
		H.trace("auto_kick", NPC.GetUnitName(target), "SKIP", "order_refused", now)
		return true
	end
end

function H.prefer_roll(me, target, now, mana, cc, reserve, adaptive, urgent)
	local w = state.ab.w
	if not H.is_ab_enabled(K.AB_W) or not H.is_ability_ready(w, mana) or mana < H.ability_mana(w, 50)
		or H.is_rooted(me) or H.is_silenced(me) or H.is_rolling(me) or cc.is_bkb then return end
	if (cfg.combo_mode or 0) == 0 and not H.fight_context(me, target, now).reason then return end
	local plan = H.combo_roll_plan(me, target, now, reserve, cc, mana, adaptive, urgent)
	if plan.ok or (plan.wait and (cc.hard_unknown or cc.hard_cc_rem > 0)) then return plan end
end

function H.target_in_zone(target)
	return NPC.HasModifier(target, "modifier_enigma_black_hole_pull_scepter")
		or NPC.HasModifier(target, "modifier_faceless_void_chronosphere_freeze")
		or NPC.HasModifier(target, "modifier_enigma_black_hole_pull")
end

function H.auto_entry(me, target, now, mana, cc, mx, my, tx, ty, tz, dist)
	if H.is_rooted(me) or H.target_in_zone(target) or state.combo.blink then return end
	if H.close_blink(target, dist, now) and not H.blink_roll_reason(me, target, cc, dist, now, false) then return end
	local ab, reserve = state.ab, H.offense_reserve()
	local adaptive_mode = (cfg.combo_mode or 0) == 0
	local adaptive = cfg.smart_entry and (adaptive_mode or cfg.play_style ~= 0)
	local ready = H.is_ability_ready(ab.w, mana)
	if dist > K.COMBO_BLINK_CLOSE and cfg.items_enable and H.is_combo_item_enabled("item_blink") and not H.is_muted(me) then
		local blink = H.find_hero_item(me, "item_blink")
		if H.is_item_ready(me, blink, mana, false) then
			local br = H.get_blink_range(me, blink)
			if dist - 110 <= br + 45 then
				local roll = H.prefer_roll(me, target, now, mana, cc, reserve, adaptive, false)
				if roll then return roll.ok and "w" or "wait" end
				local reach = math.min(dist - 110, br - 15) / dist
				local bx, by = mx + (tx - mx) * reach, my + (ty - my) * reach
				if H.insec_floor(bx, by, tz) and not H.entry_blocked(me, bx, by, true, now) and (not adaptive or H.adaptive_blink(me, target, cc, mana, reserve, now, mx, my, bx, by)) then
					return "blink"
				end
			end
		end
	end
	if ready and H.is_ab_enabled(K.AB_W) and mana >= H.ability_mana(ab.w, 50) then
		local roll = H.combo_roll_plan(me, target, now, reserve, cc, mana, adaptive, false)
		if roll.ok then return "w" end
		if roll.why == "blocked" then return nil, roll end
	end
end

function H.kick_budget(me, target, mana, now)
	local ab, ins, roll = state.ab, state.insec, state.roll
	if not cfg.two_keys or state.auto_action ~= "COMBO" or ins.auto_used or cfg.insec_vector == 3
		or not H.is_ab_enabled(K.AB_Q) or not H.is_ability_ready(ab.q, mana)
		or H.is_silenced(me) or H.is_self_channelling(target) then return 0 end
	local ctx = H.fight_context(me, target, now)
	if ctx.budget ~= nil and ctx.mana == mana then return ctx.budget end
	ctx.budget, ctx.mana = 0, mana
	if (cfg.insec_vector == 0 and ctx.reason) or H.is_petrified(target) or H.is_target_in_ally_cc(target)
		or H.is_linkens_protected(target) or H.is_spell_reflect_active(target) or H.avoid_return(me, target) then return 0 end
	local cc = H.get_unit_cc_rem(target, now)
	if cc.is_bkb or cc.is_invuln then return 0 end
	local mx, my = H.get_xyz(me)
	local tx, ty, tz = H.get_xyz(target)
	if not mx or not tx then return 0 end
	local d = H.dist2d_xy(mx, my, tx, ty)
	local spec = H.get_q_spec(me, ab.q)
	local enter = 0
	if roll.watching then
		if roll.target ~= target or roll.aborted then return 0 end
		if roll.enter_mana and not roll.moving then
			local wc = H.ability_mana(ab.w, 50)
			if mana > roll.enter_mana - wc + 5 then enter = wc end
		end
	elseif d > spec.search_aoe + 85 then
		local via = H.auto_entry(me, target, now, mana, cc, mx, my, tx, ty, tz, d)
		if via == "w" then enter = H.ability_mana(ab.w, 50)
		elseif via ~= "blink" then return 0 end
	end
	local short = enter + H.ability_mana(ab.q, 100)
	if short > mana then return 0 end
	local dest = H.auto_destination(me, target, spec, now, H.can_auto_f(me, mana - enter) == true)
	if dest then ctx.budget = short + (dest.long and H.ability_mana(ab.f, 150) or 0) end
	return ctx.budget
end

function H.auto_offense(me, now, selected)
	if not me or not now or not Entity.IsEntity(me) or not Entity.IsAlive(me) then return "COMBO" end
	local target = selected or H.acquire_target(me, {}, now)
	if not target or H.is_self_channelling(target) or H.is_self_channelling(me) or H.is_silenced(me)
		or H.is_stunned_or_hexed(me) or state.roll.watching or H.is_rolling(me) or now < H.max_cast_lock_until() then return "COMBO" end
	local ab = H.ensure_es_abilities(me)
	if H.is_ab_in_phase(ab.w) or H.is_ab_in_phase(ab.q) or H.is_ab_in_phase(ab.e) or H.is_ab_in_phase(ab.r) or H.is_ab_in_phase(ab.f) then return "COMBO" end
	local cc = H.get_unit_cc_rem(target, now)
	if cc.is_bkb or cc.is_invuln or H.avoid_return(me, target) then return "COMBO" end
	local mx, my = H.get_xyz(me)
	local tx, ty, tz = H.get_xyz(target)
	if not mx or not tx then return "COMBO" end
	local dist = H.dist2d_xy(mx, my, tx, ty)
	local mana = NPC.GetMana(me) or 0
	if cfg.auto_interrupt and cfg.combat_interrupt and now >= state.util.next_order_at then
		local pick = H.pick_interrupt(me, now, true)
		if pick and (pick.rem or pick.hold) then return "COMBO" end
	end
	if dist <= 740 then
		if H.auto_tower_kick(me, target, now, mana, dist) then return "INSEC", target end
		return "COMBO"
	end
	if H.get_mag_rem(target, now) > 0 or H.auto_entry(me, target, now, mana, cc, mx, my, tx, ty, tz, dist) then return "COMBO" end
	local reserve = H.offense_reserve()
	local can_q, can_e = H.trade_budget(ab, cc, mana)
	if H.trade_prefers_e(me, target, now, can_q, can_e) then
		local pull = H.combat_pull(me, target, now, cc, reserve)
		if pull.ok and pull.is_pending then return "COMBO" end
		if pull.ok then return "TRADE", target end
	end
	if can_q then
		local kick = H.calc_q_rock_aim(me, target, now, reserve)
		if kick.ok and not kick.is_pending and kick.dist > 740 and kick.dist <= H.get_q_spec(me, ab.q).rock_dist then
			return "TRADE", target
		end
	end
	return "COMBO"
end

function H.update_combo_focus(me, now, auto)
	local c = state.combo
	local f = c.focus
	if not f then
		f = { auto = auto }
		c.focus = f
	end
	if f.ended then return "target_lost" end
	local target = f.target
	if not target then
		target = auto and state.auto_target or H.acquire_target(me, {}, now, 1900)
		if not target then return end
		f.target = target
		if auto then
			state.auto_action = H.auto_offense(me, now, target)
			state.auto_target = target
		end
		if not auto or state.auto_action == "COMBO" then c.target = target end
		H.trace("focus", NPC.GetUnitName(target), "OBS", "acquired", now)
	end
	local valid = Entity.IsEntity(target) and Entity.IsAlive(target) and Entity.GetTeamNum(target) ~= Entity.GetTeamNum(me)
	local kick = state.auto_action == "INSEC" and state.insec.auto_kick
	local airborne = kick and kick.long and not kick.lost and now <= kick.until_at
	local expired = f.hidden_at and (now < f.hidden_at or now > f.hidden_at + 0.60) and not airborne
	if valid and not expired then
		local mx, my = H.get_xyz(me)
		local tx, ty
		if mx and not Entity.IsDormant(target) then tx, ty = H.get_xyz(target) end
		if not tx then
			if not f.hidden_at then
				f.hidden_at = now
				c.chain, c.close_drop, state.creep_hint = nil, nil, nil
				H.trace("focus", NPC.GetUnitName(target), "OBS", "target_hidden", now)
			end
			return "target_hidden"
		end
		if H.is_valid_enemy_hero(target, Entity.GetTeamNum(me)) and (airborne or H.dist2d_xy(mx, my, tx, ty) <= 1900) then
			if f.hidden_at then
				f.hidden_at = nil
				if state.auto_action == "TRADE" and state.trade then
					state.trade.done, state.trade.check_at = true, nil
				end
				H.trace("focus", NPC.GetUnitName(target), "OBS", "visible", now)
			end
			return
		end
	end
	f.target, f.ended, f.hidden_at = nil, true, nil
	c.target, c.chain, c.close_drop, state.creep_hint, state.auto_target = nil, nil, nil, nil, nil
	state.trade, state.insec.target, state.insec.follow = nil, nil, nil
	state.insec.kidnap, state.insec.auto_kick = nil, nil
	H.trace("focus", "none", "OBS", expired and "fog_timeout" or "target_lost", now)
	return "target_lost"
end

local function safe_trade_walk(me, target, now, mx, my, tx, ty, tz, dist)
	if H.is_rooted(me) or H.target_in_zone(target) or H.entry_blocked(me, tx, ty, false, now)
		or not H.insec_floor(tx, ty, tz) then return false end
	local dx, dy = H.unit_dir(tx - mx, ty - my)
	local plan = { aim_x = tx, aim_y = ty, max_dist = dist, dir_x = dx, dir_y = dy, t_hit = 0.25 }
	local support, danger, tower = H.entry_allies(me, target, plan, now)
	if tower or danger > support or (support == 0 and H.get_hp_pct(me) < 0.30) then return false end
	if cfg.play_style == 2 and (dist > 550 or (support == 0 and (dist > 340 or H.get_hp_pct(me) < 0.55))) then return false end
	return true
end

function H.allow_combo_chase(me, target, dist, now, tx, ty, tz)
	if state.active_mode ~= "COMBO" or cfg.play_style == 0 then return true end
	if dist > (cfg.play_style == 2 and 550 or 900) or H.target_in_zone(target) then return false end
	local mx, my = H.get_xyz(me)
	if not mx then return false end
	local last = state.combo.chase
	if last and last.target == target and last.style == cfg.play_style and now >= last.at and now < last.at + 0.10
		and math.abs(last.dist - dist) < 35 and H.dist2d_xy(tx, ty, last.x, last.y) < 50 then return last.safe end
	local safe = safe_trade_walk(me, target, now, mx, my, tx, ty, tz, dist)
	state.combo.chase = { target = target, style = cfg.play_style, at = now, x = tx, y = ty, dist = dist, safe = safe }
	return safe
end

local function clear_step(me, mx, my, mz, sx, sy, now)
	if not H.insec_floor(sx, sy, mz) or not H.insec_floor((sx+mx)*0.5, (sy+my)*0.5, mz)
		or H.entry_blocked(me, sx, sy, false, now) then return false end
	local team = Entity.GetTeamNum(me)
	local towers = Towers and Towers.GetAll and Towers.GetAll()
	for i = 1, towers and #towers or 0 do
		local tower = towers[i]
		if Entity.IsEntity(tower) and Entity.IsAlive(tower) and Entity.GetTeamNum(tower) ~= team then
			local x, y = H.get_xyz(tower)
			if x and H.point_to_seg_dist(x, y, mx, my, sx, sy) <= math.max(700,NPC.GetAttackRange(tower) or 0)+55 then return false end
		end
	end
	return true
end

function H.align_combo_roll(me, target, plan, mx, my, tx, ty, now, dist, cc)
	if not cfg.orbwalk or not plan or not plan.blocker or plan.why ~= "blocked" or dist < 410
		or H.get_hp_pct(me) < 0.30 or H.is_rooted(me) or H.target_in_zone(target)
		or H.is_self_channelling(target) or (cfg.chain_cc and (cc.hard_unknown or cc.hard_cc_rem > plan.t_hit + 0.18)) then return false end
	local _, _, mz = H.get_xyz(me)
	local c = state.combo
	local prev = c.align
	if prev and prev.target == target and prev.blocker == plan.blocker and now >= prev.at and now < prev.until_at
		and H.dist2d_xy(tx, ty, prev.tx, prev.ty) < 150 then
		return prev.sent and H.dist2d_xy(mx,my,prev.x,prev.y) > 10 and state.orders.serial == prev.serial
			and not H.entry_blocked(me,prev.x,prev.y,false,now)
	end
	local rec = { target=target, blocker=plan.blocker, at=now, until_at=now+0.14, tx=tx, ty=ty }
	c.align = rec
	if state.active_mode == "TRADE" and cfg.play_style ~= 0 and not safe_trade_walk(me,target,now,mx,my,tx,ty,mz,dist) then return false end
	if not H.allow_combo_chase(me, target, dist, now, tx, ty, mz) then return false end
	local support, danger, tower = H.entry_allies(me, target, plan, now)
	if tower or danger > support + 1 or (cfg.smart_entry and conserve_entry(me, support, danger, tower, true, H.get_stone_charges(me))) then return false end
	local bx, by = H.get_xyz(plan.blocker)
	bx, by = plan.block_x or bx, plan.block_y or by
	if not bx then return false end
	local dx, dy, ax, ay = plan.dir_x, plan.dir_y, plan.target_x or plan.aim_x, plan.target_y or plan.aim_y
	local sign = (bx-mx)*dy - (by-my)*dx >= 0 and 1 or -1
	local spec = H.get_w_spec(me, state.ab.w)
	local need = spec.radius + H.get_hull(plan.blocker)
	local reserve = H.offense_reserve()
	for i = 1, 3 do
		for j = 1, 2 do
			local offset = (j == 1 and sign or -sign)*i*88
			local sx, sy = mx - dy*offset, my + dx*offset
			local possible = H.point_to_seg_dist(bx,by,sx,sy,ax,ay) + plan.hit_pad >= need
			if possible and clear_step(me,mx,my,mz,sx,sy,now)
				and H.predict_roll_aim(me,target,now,true,reserve,{ origin_x=sx, origin_y=sy }).ok
				and H.order_move_pos(me,sx,sy,mz) then
				local speed = math.max(160, NPC.GetMoveSpeed and NPC.GetMoveSpeed(me) or 300)
				rec.x, rec.y, rec.sent = sx, sy, true
				rec.until_at = now + math.min(1.6, math.abs(offset)/speed + 0.18 + H.get_ping())
				rec.serial, state.orders.last_attack = state.orders.serial, nil
				H.trace("combo_w", NPC.GetUnitName(target), "MOVE", "sidestep", now,
					cfg.debug_trace and string.format(" blocker=%s offset=%.0f",NPC.GetUnitName(plan.blocker),offset) or nil)
				return true
			end
		end
	end
	return false
end

function H.review_auto_offense(me, now)
	local mode, target = state.auto_action, state.auto_target
	local trade = mode == "TRADE"
	local step = trade and state.trade or (mode == "INSEC" and state.insec.auto_kick)
	if not step or not target or not me or not now or now < step.at or state.orders.cancelled then return false end
	if step.lost then
		if trade or not step.retry_at or now < step.retry_at or not ui.combo_key:IsDown() then return false end
		step.retry_at = now + 0.10
		if step.target == target and H.is_valid_enemy_hero(target, Entity.GetTeamNum(me)) and not H.is_petrified(target)
			and not H.get_unit_cc_rem(target, now).is_invuln and (cfg.target_mode ~= 1 or H.acquire_target(me, {}) == target)
			and now >= H.max_cast_lock_until() and not H.is_rolling(me) and not H.is_self_channelling(me) then
			local mx, my = H.get_xyz(me)
			local tx, ty = H.get_xyz(target)
			if mx and tx and H.dist2d_xy(mx, my, tx, ty) <= 1900 then return true, "kick_recovery" end
		end
		return false
	end
	if not Entity.IsEntity(me) or not Entity.IsAlive(me) or not H.is_valid_enemy_hero(target, Entity.GetTeamNum(me)) then
		if not trade and step.long and now <= step.until_at and Entity.IsEntity(target) and Entity.IsAlive(target) and Entity.IsDormant(target) then return false end
		step.lost = true
		return false
	end
	if trade then
		if step.target ~= target or (not step.follow and (not step.done or (step.until_at and now <= step.until_at))) then return false end
	elseif state.insec.kicked_target ~= target or state.insec.target ~= target then
		return false
	end
	if now < (step.next_at or 0) or now < (step.check_at or 0) or state.roll.watching then return false end
	local tx, ty, tz = H.get_xyz(target)
	if not tx then
		if not trade and step.long and now <= step.until_at then return false end
		step.lost = true
		return false
	end
	if not trade and not step.landed then
		local miss = H.dist2d_xy(tx, ty, step.x, step.y)
		local statue = step.long and H.is_petrified(target)
		if now > step.until_at then
			step.lost, step.retry_at = true, now + 0.10
			H.trace("auto_kick", NPC.GetUnitName(target), "SKIP", "landing_unconfirmed", now, cfg.debug_trace and string.format(" miss=%.0f", miss) or nil)
			return false
		end
		if miss > 140 or statue then return false end
		step.landed = true
		H.trace("auto_kick", NPC.GetUnitName(target), "OBS", "landed", now)
	end
	local pending = state.stones.pending
	if pending and now < pending.expire_at then return false end
	if now < H.max_cast_lock_until() or now < state.combo.next_order_at or H.is_rolling(me)
		or H.is_stunned_or_hexed(me) or H.is_silenced(me) or H.is_self_channelling(me) then return false end
	local mx, my = H.get_xyz(me)
	if not mx then return false end
	local dist = H.dist2d_xy(mx, my, tx, ty)
	if dist > 1900 or (cfg.target_mode == 1 and H.acquire_target(me, {}) ~= target) then return false end
	local ab = H.ensure_es_abilities(me)
	if H.is_ab_in_phase(ab.w) or H.is_ab_in_phase(ab.q) or H.is_ab_in_phase(ab.e)
		or H.is_ab_in_phase(ab.r) or H.is_ab_in_phase(ab.f) then return false end
	step.check_at = now + 0.10
	local cc = H.get_unit_cc_rem(target, now)
	if cc.is_bkb or cc.is_invuln then return false end
	local chain = state.combo.chain
	local linked = trade and chain and chain.trade and chain.target == target and now <= chain.end_at
	local reason
	if cfg.auto_interrupt and cfg.combat_interrupt and now >= state.util.next_order_at
		and NPC.GetChannellingAbility and NPC.GetChannellingAbility(target) then
		local pick = H.pick_interrupt(me, now, true)
		if pick and pick.target == target and pick.rem and (pick.kind ~= "E"
			or (not pick.cmd.is_pending and not (linked and pick.cmd.need_stone))) then
			reason = "interrupt"
		end
	end
	if not reason and H.avoid_return(me, target) then return false end
	if not reason and dist <= 420 then reason = "close" end
	if not reason then
		local blocked
		reason, blocked = H.auto_entry(me, target, now, NPC.GetMana(me) or 0, cc, mx, my, tx, ty, tz, dist)
		if trade and step.done and blocked and dist >= 410 and cfg.orbwalk then
			step.side_at, step.side_plan = now, blocked
			return false
		end
	end
	if not reason and trade and step.done and cfg.orbwalk and dist <= 740 and safe_trade_walk(me, target, now, mx, my, tx, ty, tz, dist) then
		reason = "walk"
		if state.combo.focus then state.combo.focus.walk = true end
	end
	if not reason then
		if trade and step.done then
			H.hud_hint("W", "wait_entry", target, now)
			if not step.wait_logged then
				H.trace("trade", NPC.GetUnitName(target), "SKIP", "wait_entry", now)
				step.wait_logged = true
			end
		end
		return false
	end
	if linked then chain.trade, chain.from_trade = nil, true end
	return true, reason
end

function H.tick_trade(me, now)
	if not me or not now then return end
	state.active_mode = "TRADE"
	local t = state.trade
	if not t then
		t = { at = now }
		state.trade, state.combo.chain = t, nil
		if state.auto_action == "TRADE" then
			t.target = state.auto_target
		else
			t.target = H.acquire_target(me, t)
		end
	end
	if t.done then
		if t.side_at == now and t.side_plan and state.auto_action == "TRADE" and state.auto_target == t.target then
			local plan = t.side_plan
			t.side_plan = nil
			local mx, my = H.get_xyz(me)
			local tx, ty = H.get_xyz(t.target)
			if mx and tx then
				H.align_combo_roll(me, t.target, plan, mx, my, tx, ty, now, H.dist2d_xy(mx,my,tx,ty), H.get_unit_cc_rem(t.target, now))
			end
		end
		return
	end
	local target = t.target
	local team = Entity.GetTeamNum(me)
	if not H.is_valid_enemy_hero(target, team) or state.roll.watching or H.is_rolling(me) or H.is_self_channelling(me)
		or H.is_stunned_or_hexed(me) or H.is_silenced(me) or now > t.at + 3.2 or now < t.at then
		t.done = true
		return
	end
	if now < H.max_cast_lock_until() or (t.next_at and now < t.next_at) then return end
	local ab = H.get_es_abilities(me)
	if H.is_ab_in_phase(ab.w) or H.is_ab_in_phase(ab.q) or H.is_ab_in_phase(ab.e) or H.is_ab_in_phase(ab.r) or H.is_ab_in_phase(ab.f) then return end
	local mana = NPC.GetMana(me) or 0
	local cc = H.get_unit_cc_rem(target, now)
	if cc.is_bkb or cc.is_invuln or H.avoid_return(me, target) then t.done = true return end
	local _, _, tz = H.get_xyz(target)
	local reserve = H.offense_reserve()
	local can_q, can_e, budget, qc, ec = H.trade_budget(ab, cc, mana, t.spent)
	local stone
	if t.follow then
		local c, s = H.chain_stone(me, target, now, true)
		if not c then t.done = true return end
		if not s or not c.moved or (t.action == "Q" and not c.ready_q) then return end
		stone = s.ent
	elseif t.until_at then
		local waiting
		stone, waiting = H.trade_pick_stone(t, now)
		if not stone then t.done = not waiting return end
	else
		local want_e = H.trade_prefers_e(me, target, now, can_q, can_e)
		t.action = want_e and "E" or "Q"
	end
	local plan
	if t.action == "E" then
		if not can_e or H.reserve_ally_e(me, now) then t.done = true return end
		plan = H.combat_pull(me, target, now, cc, reserve, stone)
		if not plan.ok and t.follow and (plan.wait or plan.why == "no_stones") then return end
		if not plan.ok and not t.follow and not stone and not plan.wait then H.maybe_creep_hint(me, target, cc, now, reserve) end
		if not plan.ok and can_q and not stone and not t.follow then t.action = "Q" end
	end
	if t.action == "Q" then
		if not can_q then t.done = true return end
		plan = H.calc_q_rock_aim(me, target, now, reserve)
		if t.follow and (plan.need_stone or plan.why == "no_stones") then return end
		if t.wave == nil and plan.ok then t.wave = H.trade_wave(me, plan.aim_x, plan.aim_y) end
	end
	if not plan or not plan.ok or plan.is_pending or (stone and plan.stone ~= stone) then t.done = true return end
	if plan.need_stone then
		if t.follow or t.until_at then t.done = true return end
		t.exclude = {}
		for i = 1, state.stones.n do t.exclude[state.stones.list[i].ent] = true end
		t.x, t.y, t.until_at = plan.stone_x, plan.stone_y, now + 0.32 + H.get_ping()
		if not H.place_stone(me, t.x, t.y, tz, now, reserve, false) then t.done = true end
		return
	end
	local sent
	if t.action == "E" then
		sent = H.execute_e_plan(me, plan, tz, now, "trade_e", NPC.GetUnitName(target), true)
		t.next_at = now + H.get_e_spec(me, ab.e).cast_point + H.get_ping() + 0.05
		if sent then H.track_combo_wait(now, t.next_at, nil, t) end
		t.action, t.spent = "Q", budget - ec
	else
		sent = H.execute_q_plan(me, target, plan, tz, now, "trade_q", reserve, true)
		t.next_at = now + H.get_ping() + 0.05
		if sent then H.track_combo_wait(now, nil, nil, t) end
		t.action, t.spent = "E", budget - qc
	end
	t.done = not sent or t.follow == true or (t.action == "E" and (t.spent < ec or not can_e)) or (t.action == "Q" and (t.spent < qc or not can_q))
	t.follow = true
	if t.done and (not sent or state.auto_action ~= "TRADE") then state.combo.chain = nil end
end

function H.is_in_static_stasis(target, now)
	if not target or not NPC then
		return false, 0
	end
	local ts = tonumber(now) or 0
	local best = 0
	local found = false
	if type(NPC.GetModifiers) == "function" and Modifier and type(Modifier.GetName) == "function" then
		local mods = NPC.GetModifiers(target)
		if type(mods) == "table" then
			for i = 1, #mods do
				local mod = mods[i]
				if mod then
					local name = Modifier.GetName(mod) or ""
					if K.STASIS_MODS[name] then
						local die = (type(Modifier.GetDieTime) == "function") and Modifier.GetDieTime(mod) or 0
						if type(die) ~= "number" or die <= 0 or die > ts then
							found = true
							local rem = (type(die) == "number" and die > ts) and (die - ts) or 99
							if rem > best then best = rem end
						end
					end
				end
			end
		end
	end
	return found, best
end

function H.is_ab_in_phase(ab)
	return ab ~= nil and Ability ~= nil and type(Ability.IsInAbilityPhase) == "function" and Ability.IsInAbilityPhase(ab) == true
end

function H.get_mag_rem(target, now, require_expiry)
	if not target or not NPC or type(NPC.GetModifier) ~= "function" then
		return 0
	end
	local mod = NPC.GetModifier(target, K.MOD_MAGNETIZE)
	if not mod then
		return 0
	end
	local die = (Modifier and type(Modifier.GetDieTime) == "function") and Modifier.GetDieTime(mod) or 0
	if type(die) ~= "number" or not (die > 0 and die < math.huge) then
		if require_expiry then return nil end
		return 1.0
	end
	return math.max(0, die - now)
end

function H.watch_fight_blink(target, x, y, now, action, item, ox, oy)
	local previous = item and state.combo.blink_entry
	state.combo.blink_entry = nil
	state.combo.blink = { target = target, x = x, y = y, action = action, at = now, until_at = now + 0.30 + H.get_ping(),
		item = item, ox = ox, oy = oy, previous = previous }
end

function H.update_fight_blink(me, mode, now)
	local s = state.combo
	local b = s.blink or s.blink_entry
	if not b then return end
	local target = b.target
	if mode == "ESCAPE" or now < b.at or state.roll.moving and state.roll.watching
		or (target and (not Entity.IsEntity(target) or not Entity.IsAlive(target))) then
		s.blink, s.blink_entry = nil, nil
		return
	end
	local mx, my = H.get_xyz(me)
	if not mx then return end
	local tx, ty
	if target and not Entity.IsDormant(target) then tx, ty = H.get_xyz(target) end
	local dist = tx and H.dist2d_xy(mx, my, tx, ty)
	if s.blink then
		local arrived = H.dist2d_xy(mx, my, b.x, b.y) <= 120
		if b.item then
			local dx, dy, length = H.unit_dir(b.x - b.ox, b.y - b.oy)
			local step = (mx-b.ox)*dx + (my-b.oy)*dy
			local cross = math.abs((mx-b.ox)*dy - (my-b.oy)*dx)
			local cd = Entity.IsAbility(b.item) and Ability.GetCooldown and Ability.GetCooldown(b.item) or 0
			local jump = step > 110 + 700 * math.max(0, now - b.at)
			arrived = step >= math.min(100, length*0.65) and cross <= 120
				and ((arrived and (jump or cd > 0)) or (jump and cd > 0 and length > 1150))
		end
		if not arrived and now < b.until_at then return end
		s.blink = nil
		if arrived then
			s.blink_entry, b.touch, b.previous, b.item = b, now, nil, nil
		else
			s.blink_entry = b.previous
		end
		if cfg.debug_trace then
			H.trace(b.action, target and NPC.GetUnitName(target) or "ground", "OBS", arrived and "arrived" or "unconfirmed", now,
				string.format(" es_range=%.0f", dist or -1))
		end
		if not arrived then return end
	end
	if not target then
		if now - b.touch > 2.5 then s.blink_entry = nil end
		return
	end
	if dist and dist <= K.COMBO_BLINK_CLOSE then
		b.far_at = nil
		b.touch = now
	elseif dist then
		b.far_at = b.far_at or now
		if dist >= K.COMBO_BLINK_CLOSE + 100 or now - b.far_at >= 0.10 then s.blink_entry = nil end
	end
	if now - b.touch > 6 then s.blink_entry = nil end
end

function H.close_blink(target, dist, now)
	local b = state.combo.blink_entry
	if not b then return end
	if not b.target and dist <= K.COMBO_BLINK_CLOSE and now - b.touch <= 2.5 then b.target = target end
	if b.target == target then return b end
end

function H.attack_before_roll(me, target, dist, lead, now)
	if not cfg.orbwalk or H.is_disarmed(me) or H.has_state_safe(target, "MODIFIER_STATE_ATTACK_IMMUNE")
		or not NPC.GetArmorDamageMultiplier or not NPC.GetTrueDamage or not NPC.GetAttackAnimPoint
		or not NPC.GetBarriers or not NPC.GetHealthRegen or not NPC.IsKillable or not NPC.IsKillable(target) then return false end
	if NPC.HasModifier(me, "modifier_tinker_laser_blind")
		or NPC.HasModifier(me, "modifier_keeper_of_the_light_blinding_light")
		or NPC.HasModifier(me, "modifier_riki_smoke_screen")
		or NPC.HasModifier(target, "modifier_windrunner_windrun")
		or NPC.HasModifier(target, "modifier_phantom_assassin_blur_active")
		or NPC.HasModifier(target, "modifier_item_crimson_guard_extra")
		or NPC.HasModifier(target, "modifier_tidehunter_kraken_shell")
		or NPC.HasModifier(target, "modifier_abaddon_borrowed_time")
		or NPC.HasModifier(target, "modifier_dazzle_shallow_grave")
		or NPC.HasModifier(target, "modifier_oracle_false_promise_timer")
		or NPC.HasModifier(target, "modifier_troll_warlord_battle_trance")
		or NPC.HasModifier(target, "modifier_ursa_enrage")
		or (NPC.HasModifier(target, "modifier_medusa_mana_shield") and NPC.GetMana and (NPC.GetMana(target) or 0) > 10) then
		return false
	end
	local bonus = NPC.GetAttackRangeBonus and NPC.GetAttackRangeBonus(me) or 0
	local reach = (NPC.GetAttackRange(me) or 150) + bonus + H.get_hull(me) + H.get_hull(target)
	if dist > reach then return false end
	local windup = NPC.GetAttackAnimPoint(me)
	local turn = NPC.GetTimeToFace and NPC.GetTimeToFace(me, target) or 0
	if not windup or windup <= 0 then return false end
	local bat = (NPC.GetAttackTime and NPC.GetAttackTime(me)) or 1.7
	local spa = NPC.GetSecondsPerAttack and NPC.GetSecondsPerAttack(me, false) or 0
	if spa > bat and bat > 0 then windup = windup * (spa / bat) end
	local cd_rem = 0
	local atk_at = state.orders.attack_at
	if spa > windup and atk_at and now >= atk_at then
		local dt = now - atk_at
		if dt >= windup and dt < spa then cd_rem = spa - dt end
	end
	local eta = cd_rem + windup + turn + H.get_ping()
	if eta >= lead - 0.04 then return false end
	if NPC.IsRunning and NPC.IsRunning(target) then
		local x, y = H.predict_pos(target, eta, now)
		local mx, my = H.get_xyz(me)
		if not x or not mx or H.dist2d_xy(mx, my, x, y) > reach then return false end
	end
	local bars = NPC.GetBarriers(target)
	if not bars then return false end
	local shield = (bars.physical and bars.physical.current or 0) + (bars.all and bars.all.current or 0)
	local hp = (Entity.GetHealth(target) or 0) + shield + math.max(0, NPC.GetHealthRegen(target) or 0) * eta
	return hp > 0 and hp + 1 < (NPC.GetTrueDamage(me) or 0) * math.min(1, NPC.GetArmorDamageMultiplier(target) or 0)
end

function H.blink_roll_reason(me, target, cc, dist, now, urgent)
	if cc.is_invuln or H.target_in_zone(target) then return nil, nil, "zone" end
	if cc.is_bkb or H.is_debuff_immune(target) then return nil, nil, "bkb" end
	if cc.hard_unknown then return nil, nil, "wait_chain_cc" end
	if urgent and cc.hard_cc_rem <= 0 then
		local name, item, rem = H.get_enemy_channel_info(target, now, false)
		if name and rem and rem > 0 and (item or cc.silence_rem <= 0) then return "interrupt", rem end
	end
	if cc.hard_cc_rem <= 0 and dist >= 300 and not cc.is_immobile then
		local tr = state.tracks[target]
		if tr and tr.running and tr.straight_age >= 0.15 then
			local mx, my = H.get_xyz(me)
			local x, y = H.predict_pos(target, 0.60, now)
			if mx and x and H.dist2d_xy(mx, my, x, y) > math.max(480, dist + 115) then return "chase" end
		end
	end
	local entry = state.combo.blink_entry
	if not entry or entry.target ~= target then return end
	local w = state.ab.w
	local lead = H.ab_val(w, "delay", K.ROLL_DEFAULT_DELAY) + H.get_ping()
		+ math.max(0, dist - H.ab_val(w, "radius", K.ROLL_DEFAULT_RADIUS) - H.get_hull(target) + 15) / H.ab_val(w, "speed", K.ROLL_DEFAULT_SPEED)
	if cc.hard_cc_rem > lead + 0.06 then return nil, nil, "wait_chain_cc" end
	local health = Entity.GetHealth(target) or 0
	if health > 0 and H.roll_finishes(me, target, lead) then
		if H.attack_before_roll(me, target, dist, lead, now) then
			if not entry.strike_at or now < entry.strike_at then entry.strike_at = now end
			if now - entry.strike_at <= lead + 0.12 then return nil, nil, "attack_first" end
		end
		return "finish"
	end
	entry.strike_at = nil
	if cc.hard_cc_rem > 0 then
		if cfg.chain_cc and cc.hard_cc_rem >= lead - 0.24 and (H.is_stunned_or_hexed(target)
			or NPC.HasModifier(target, "modifier_stunned") or NPC.HasModifier(target, "modifier_sheepstick_debuff")) then
			return "chain_control"
		end
		return nil, nil, "wait_chain_cc"
	end
	if H.focused_ally and H.focused_ally(me, target, now) then return "protect_ally" end
	return nil, nil, "blink_close"
end

function H.close_roll_plan(me, target, now, reserve, cc, mana, adaptive, reason, rem)
	local plan = H.predict_roll_aim(me, target, now, false, reserve)
	if (plan.why == "range" or (plan.ok and rem and rem <= plan.t_hit + 0.05)) and not plan.existing_rock then
		plan = H.predict_roll_aim(me, target, now, true, reserve)
	end
	if not plan.ok then return plan end
	if rem and rem <= plan.t_hit + 0.05 then plan.ok, plan.why = false, "channel_late"
	elseif reason == "chain_control" and (cc.hard_cc_rem > plan.t_hit + 0.06 or cc.hard_cc_rem < plan.t_hit - 0.24) then
		plan.ok, plan.wait, plan.why = false, true, "wait_chain_cc"
	elseif reason == "finish" and not H.roll_finishes(me, target, plan.t_hit) then
		plan.ok, plan.why = false, "blink_close"
	elseif adaptive then
		plan = H.adaptive_roll(me, target, plan, cc, mana, reserve, now, reason == "interrupt", true)
	end
	return plan
end

function H.try_blink_to(me, bx, by, tz, now, trace_act, tname)
	if not cfg.items_enable or H.is_muted(me) or H.is_rooted(me) then
		return false
	end
	local blink, bnm = H.find_hero_item(me, "item_blink")
	local mana = (NPC and type(NPC.GetMana) == "function") and NPC.GetMana(me) or 0
	if not H.is_item_ready(me, blink, mana, false) then
		return false
	end
	local mx, my = H.get_xyz(me)
	if not mx then
		return false
	end
	local br = H.get_blink_range(me, blink)
	local udx, udy, d = H.unit_dir(bx - mx, by - my)
	if d > (br + 45) then
		return false
	end
	local cx, cy = bx, by
	if d > (br - 15) and d > 0.001 then
		cx = mx + udx * (br - 15)
		cy = my + udy * (br - 15)
	end
	if GridNav and type(GridNav.IsTraversable) == "function" then
		if not GridNav.IsTraversable(Vector(cx, cy, tz or 0)) then
			return false
		end
	end
	if H.order_cast_pos(me, blink, cx, cy, tz or 0, false) then
		if trace_act == "combo_blink" then
			H.watch_fight_blink(state.combo.target, cx, cy, now, trace_act)
		end
		H.trace(bnm or "item_blink", tname, "CAST", trace_act, now)
		return true
	end
	return false
end

function H.review_roll(me, mode, now)
	local r = state.roll
	if r.watching and r.aborted then return true end
	local check = r.review
	if not check then return false end
	if r.owner ~= me or r.id ~= check.id or mode ~= check.mode or now < check.at then
		r.review = nil
		return false
	end
	local elapsed = now - check.at
	if elapsed <= 0.12 and r.moving and not check.actual and H.observe_roll_contact(me, r, now) then
		check.actual = r.hit
		H.trace("roll_result", NPC.GetUnitName(r.hit), "OBS", r.result, now)
		if r.hit == check.target then
			r.review = nil
			return false
		end
		if mode == "INSEC" then state.insec.intercept = r.hit end
	end
	if elapsed < 0.12 then return true end
	local actual = check.actual
	if mode == "COMBO" and actual and elapsed < 0.30 and H.is_valid_enemy_hero(actual, Entity.GetTeamNum(me)) then
		if H.is_silenced(me) or H.is_stunned_or_hexed(me) or H.is_self_channelling(me) or now < H.max_cast_lock_until() then return true end
		local mana = NPC.GetMana(me) or 0
		if H.is_ab_enabled(K.AB_R) and H.is_ability_ready(state.ab.r, mana) and H.is_valid_enemy_hero(check.target, Entity.GetTeamNum(me)) and H.try_combo_r(me, check.target, now, 2) then
			r.review = nil
			return true
		end
		if cfg.cross_silence and K.SAVER_HEROES[NPC.GetUnitName(actual)] and H.is_ab_enabled(K.AB_E) and H.is_ability_ready(state.ab.e, mana) then
			local cc = H.get_unit_cc_rem(actual, now)
			local main = check.target
			if H.is_valid_enemy_hero(main, Entity.GetTeamNum(me)) and not cc.is_bkb and not cc.is_invuln and cc.silence_rem <= 0.25 then
				local spec = H.get_e_spec(me, state.ab.e)
				local ep = H.combat_pull(me, actual, now, cc, H.offense_reserve())
				local _, _, z = H.get_xyz(actual)
				local tx, ty = H.get_xyz(main)
				local ax, ay = H.get_xyz(actual)
				if ax and tx and H.dist2d_xy(ax, ay, tx, ty) <= 950 and ep.ok and not H.avoid_return(me, actual) then
					local acted, sent = H.execute_e_plan(me, ep, z, now, "combo_e_intercept", NPC.GetUnitName(actual))
					if sent then
						H.track_combo_wait(now, now + spec.cast_point + H.get_ping() + (ep.need_stone and 0.08 or 0.04))
						r.review = nil
					end
					if acted then return true end
				end
			end
		end
		return true
	end
	r.review = nil
	return false
end

local function combo_item_wait(now, delay)
	if state.orders.last_cast_lock > now then
		state.combo.cast_lock_until = state.orders.last_cast_lock
		state.orders.last_cast_lock = 0
		state.combo.next_order_at = now + delay
	else
		H.track_combo_wait(now, nil, now + delay)
	end
end

function H.tick_combo(me, now)
	if not me or not now then
		return
	end
	H.get_es_abilities(me)
	state.active_mode = "COMBO"
	if H.is_ab_in_phase(state.ab.q) or awaiting_drop(now) or H.review_roll(me, "COMBO", now) then return end
	local old = state.combo.target
	local target = H.acquire_target(me, state.combo, now)
	if old ~= target then state.combo.chain, state.combo.align, state.combo.close_drop = nil, nil, nil end
	if not target then
		H.trace("combo", "none", "SKIP", "no_target", now)
		return
	end
	if H.is_stunned_or_hexed(me) then
		return
	end
	local mx, my = H.get_xyz(me)
	local tx, ty, tz = H.get_xyz(target)
	if not mx or not tx then
		return
	end
	local dist = H.dist2d_xy(mx, my, tx, ty)
	local mana = (NPC and type(NPC.GetMana) == "function") and NPC.GetMana(me) or 0
	local tname = NPC.GetUnitName(target)
	if H.is_self_channelling(me) then
		H.try_use_immediate_buffs(me, target, dist, now, mana, true)
		return
	end
	if not state.frame_in_update and (state.combo.blink or state.combo.blink_entry) then H.update_fight_blink(me, state.active_mode, now) end
	if state.combo.blink then return end
	local w = state.ab.w
	if state.roll.watching or H.is_ab_in_phase(w) then
		H.try_use_immediate_buffs(me, target, dist, now, mana, false, true, true)
		return
	end
	if H.is_ab_in_phase(state.ab.e) or H.is_ab_in_phase(state.ab.r) or H.is_ab_in_phase(state.ab.f) then
		if state.insec.r_before_kick and now < state.insec.r_before_kick then return end
		H.try_use_immediate_buffs(me, target, dist, now, mana, true, false, true)
		return
	end
	if now < H.max_cast_lock_until() or now < state.combo.next_order_at then
		return
	end
	local ping = H.get_ping()
	if cfg.distiller_ally and H.try_use_distiller_ally_heal(me, now, mana) then
		state.combo.next_order_at = now + 0.04
		return
	end
	local cc = H.get_unit_cc_rem(target, now)
	local reserve = H.offense_reserve()
	local fast_items = (cfg.combo_mode or 0) == 0
	local adaptive = cfg.smart_entry and (fast_items or cfg.play_style ~= 0)
	local zone = H.target_in_zone(target)
	local hold_position = zone
	local pull = H.pull_in_flight(me,target,now)
	local roll_blocked
	local avoid = H.avoid_return(me, target)

	if cc.is_invuln and not avoid then
		local is_stasis, stasis_rem = H.is_in_static_stasis(target, now)
		if is_stasis and cfg.timed_stasis and (not H.is_rooted(me)) and (not H.is_silenced(me)) and H.is_ab_enabled(K.AB_W) and H.is_ability_ready(w, mana) and stasis_rem < 5.0 then
			local plan = H.predict_roll_aim(me, target, now, true, reserve, { fixed = true })
			if adaptive and cfg.play_style ~= 0 and plan.ok then
				plan = H.adaptive_roll(me, target, plan, cc, mana, reserve, now, false)
			end
			if plan.ok and stasis_rem <= plan.t_end and stasis_rem >= math.max(0.15, plan.t_hit - 0.15) then
				if H.order_cast_pos(me, w, tx, ty, tz, false) then
					H.start_roll_watch(me, tx, ty, target, plan.use_rock and not plan.existing_rock, now, false, plan.use_rock, reserve, { kind = "stasis", at = now + stasis_rem })
					state.combo.next_order_at = now + 0.08
					H.trace("combo_w", tname, "CAST", "timed_stasis", now)
					return
				end
			end
		end
		if dist > 300 and not H.is_rooted(me) and not zone and H.allow_combo_chase(me, target, dist, now, tx, ty, tz) then
			local udx, udy = H.unit_dir(mx - tx, my - ty)
			H.order_move_pos(me, tx + udx * 240, ty + udy * 240, tz)
			state.combo.next_order_at = now + 0.05
		end
		return
	end

	if state.auto_action == "COMBO" and not state.insec.auto_used and dist <= 420 and not avoid
		and not cc.is_bkb and not H.is_silenced(me) and not H.is_self_channelling(target) then
		local r_ready = H.is_ab_enabled(K.AB_R) and H.is_ability_ready(state.ab.r, mana)
		if H.try_combo_kick(me, target, dist, mana, cc, now, r_ready) then return end
	end
	if H.try_use_immediate_buffs(me, target, dist, now, mana, false, false, true) then
		H.track_combo_wait(now, nil, now + (state.orders.last_instant and 0.025 or 0.034))
		return
	end
	if avoid then
		if not H.is_silenced(me) and not H.is_rolling(me) and H.is_ab_enabled(K.AB_R) and H.is_ability_ready(state.ab.r, mana) then
			H.try_combo_r(me, target, now, 1)
		end
		return
	end

	local preferred
	if not pull and not zone and not H.close_blink(target, dist, now) and cfg.items_enable and not cc.is_bkb and dist > K.COMBO_BLINK_CLOSE and H.is_combo_item_enabled("item_blink")
		and H.is_item_ready(me, H.find_hero_item(me, "item_blink"), mana, false) then
		preferred = H.prefer_roll(me, target, now, mana, cc, reserve, adaptive, H.is_self_channelling(target))
		local udx, udy = H.unit_dir(mx - tx, my - ty)
		local bx, by = tx + udx * 110, ty + udy * 110
		if preferred then
			H.trace("combo_blink", tname, "SKIP", preferred.ok and "prefer_w" or "wait_chain_cc", now)
		elseif adaptive and not H.adaptive_blink(me, target, cc, mana, reserve, now, mx, my, bx, by) then
			hold_position = true
			H.trace("combo_blink", tname, "SKIP", "risk", now)
		elseif H.try_blink_to(me, bx, by, tz, now, "combo_blink", tname) then
			state.combo.next_order_at = now + 0.05
			return
		end
	end

	if fast_items or dist <= 900 then
		local pre_res = H.try_use_offensive_items(me, target, cc, dist, now, mana, fast_items, nil, nil, not fast_items)
		if pre_res then
			combo_item_wait(now, 0.05)
			return
		end
	end

	if not H.is_silenced(me) then
		local q = state.ab.q
		local e = state.ab.e
		local r = state.ab.r
		local e_spec = H.get_e_spec(me, e)
		local e_range = math.min(e_spec.stone_range, H.get_d_range(me, state.ab.d))
		local opener = H.choose_combo_opener(me, target, cc, dist, e_range, mana)

		local e_ready = (now < (state.combo.e_sent_at or 0) or now >= (state.combo.e_sent_until or 0)) and H.is_ab_enabled(K.AB_E) and H.is_ability_ready(e, mana)
		local r_ready = H.is_ab_enabled(K.AB_R) and H.is_ability_ready(r, mana)
		local urgent = H.is_self_channelling(target)
		local chain, linked = H.chain_stone(me, target, now, nil)
		if chain and (not cfg.stone_chain or not cfg.single_stone_eco) then state.combo.chain, chain = nil, nil end
		if adaptive and not urgent and r_ready and dist <= 740 and H.try_combo_r(me, target, now, 2) then return end
		if adaptive and not urgent and e_ready and (cc.hard_cc_rem >= 0.4 or cc.silence_rem >= 0.5)
			and H.try_combo_silence(me, target, cc, e_spec, reserve, now, true) then return end
		if opener == "E" and e_ready and not cc.is_bkb then
			if H.try_combo_silence(me, target, cc, e_spec, reserve, now, false) then return end
		end
		if chain and linked and chain.action == "Q" and chain.moved and e_ready and not cc.is_bkb and cc.silence_rem <= 0.35 then
			local ep = H.combat_pull(me, target, now, cc, reserve, linked.ent)
			if ep.ok then
				local acted, sent = H.execute_e_plan(me, ep, tz, now, "combo_e_return", tname)
				if sent then H.track_combo_wait(now, now + e_spec.cast_point + ping + 0.04, now + 0.08) end
				if acted then return end
			end
		end
		local entry = H.close_blink(target, dist, now)
		local ready_w = H.is_ab_enabled(K.AB_W) and not H.is_rooted(me) and not H.is_rolling(me)
		local reason, rem, hold, blocked
		if ready_w and mana < H.ability_mana(w, 50) then
			hold = "mana"
		elseif ready_w and w and Entity.IsAbility(w) and Ability.GetCooldown and (Ability.GetCooldown(w) or 0) > 0 then
			hold = "w_cooldown"
		elseif ready_w and H.is_ability_ready(w, mana) then
			if cc.is_bkb or H.is_debuff_immune(target) then hold = "bkb"
			elseif H.pending_control(target, now, true) then hold = "wait_chain_cc"
			elseif zone then hold = "zone"
			elseif pull and not urgent then hold = "pull_in_flight"
			elseif entry then reason, rem, hold = H.blink_roll_reason(me, target, cc, dist, now, urgent) end
			if not hold and (not entry or reason) then
				local plan = entry and H.close_roll_plan(me, target, now, reserve, cc, mana, adaptive, reason, rem)
					or preferred or H.combo_roll_plan(me, target, now, reserve, cc, mana, adaptive, urgent)
				if H.hud_plan then H.hud_plan("W", target, plan.aim_x, plan.aim_y, now, plan.blocker) end
				if plan.ok then
					if H.order_cast_pos(me, w, plan.aim_x, plan.aim_y, tz, false) then
						H.start_roll_watch(me, plan.aim_x, plan.aim_y, target, (plan.use_rock and not plan.existing_rock), now, false, plan.use_rock, reserve)
						state.combo.next_order_at = now + 0.08
						state.roll.enter_mana = mana
						if reason and reason ~= "interrupt" then H.hud_hint("W", reason, target, now) end
						H.trace("combo_w", tname, "CAST", reason or (plan.offset and "roll_offset" or "roll"), now)
						return
					end
				else
					hold = plan.why
					if plan.blocker then
						blocked = plan
						H.hud_hint("W", "blocked", plan.blocker, now)
					end
					hold_position = hold_position or plan.wait == true
				end
			end
		elseif ready_w and cfg.debug_trace then
			hold = "w_unavailable"
		end
		if hold then
			roll_blocked = hold == "zone" or hold == "blocked" or hold == "range" or hold == "dodged"
			if hold ~= "pull_in_flight" and hold ~= "blocked" and hold ~= "range" and hold ~= "dodged" and hold ~= "w_cooldown" and hold ~= "w_unavailable" then H.hud_hint("W", hold, target, now) end
			if cfg.debug_trace and (not entry or entry.logged ~= hold) then
				if entry then entry.logged = hold end
				H.trace("combo_w", tname, "SKIP", hold, now, string.format(" es_range=%.0f", dist))
			end
		end
		if r_ready and dist <= 740 and H.try_combo_r(me, target, now, 1) then return end
		if blocked and dist >= 410 then
			if H.align_combo_roll(me, target, blocked, mx, my, tx, ty, now, dist, cc) then return end
			hold_position = true
		end
		if e_ready then
			if H.try_combo_silence(me, target, cc, e_spec, reserve, now, false) then return end
			H.maybe_creep_hint(me, target, cc, now, reserve)
		end

		local safe_q = state.combo.close_drop == target or (state.auto_action == "COMBO"
			and dist <= H.get_q_spec(me, q).search_aoe + 60
			and (H.fight_context(me, target, now).reason or H.is_target_in_ally_cc(target)))
		local defer_q_for_eco = cfg.single_stone_eco and e_ready and not cc.is_bkb and cc.silence_rem <= 0.35
			and cc.hard_cc_rem <= 0.45 and dist <= e_range and not H.find_stone_near(mx, my, 188, true, now)
		if not defer_q_for_eco and now >= (state.combo.q_rock_until or 0) and H.is_ab_enabled(K.AB_Q) and H.is_ability_ready(q, mana) and not cc.is_bkb then
			local qplan = H.calc_q_rock_aim(me, target, now, reserve)
			local wait_for_return = chain and (chain.from_trade and chain.action == "Q"
				or chain.action == "E" and qplan.need_stone and (not linked or not chain.ready_q))
			if safe_q and qplan.ok and not wait_for_return then
				if qplan.need_stone then
					if state.combo.close_drop ~= target and not state.stones.pending
						and H.place_stone(me, qplan.stone_x, qplan.stone_y, tz, now, reserve, false) then
						state.combo.close_drop = target
						state.combo.next_order_at = now + 0.06
						H.trace("combo_q_rock", tname, "OBS", "wait_stone", now)
						return
					end
					qplan.ok = false
				elseif not qplan.stone or qplan.is_pending or not Entity.IsEntity(qplan.stone) or not Entity.IsAlive(qplan.stone) then
					qplan.ok = false
				end
			end
			if qplan.ok and not wait_for_return and not (cfg.stone_chain and qplan.is_pending) then
				local acted, sent = H.execute_q_plan(me, target, qplan, tz, now, "combo_q_rock", reserve)
				if acted then
					state.combo.close_drop = nil
					if sent then
						H.track_combo_wait(now, qplan.need_stone and now + 0.30 + ping or nil, now + 0.08)
					else
						state.combo.next_order_at = now + 0.025
					end
					return
				end
			end
		end

		local sbf = not (safe_q and (state.stones.pending or state.combo.close_drop == target))
			and H.try_stone_burst_f(me, target, cc, now, mana, reserve)
		if sbf then
			state.combo.cast_lock_until = now + ((sbf == "cast_f") and 0.20 or 0.08) + ping + 0.04
			state.combo.next_order_at = now + 0.08
			return
		end
	end

	local off_res = H.try_use_offensive_items(me, target, cc, dist, now, mana, fast_items, nil, nil, false, roll_blocked)
	if off_res then
		combo_item_wait(now, 0.05)
		return
	end

	if H.try_use_immediate_buffs(me, target, dist, now, mana, false, false, false) then
		H.track_combo_wait(now, nil, now + (state.orders.last_instant and 0.025 or 0.034))
		return
	end

	if zone or (hold_position and dist > (NPC.GetAttackRange(me) or 150)) then return end
	local focus = state.combo.focus
	if focus and focus.walk then
		if dist <= 420 then focus.walk = nil
		elseif dist > 740 or not safe_trade_walk(me, target, now, mx, my, tx, ty, tz, dist) then
			H.hud_hint("W", "wait_entry", target, now)
			return
		end
	end
	H.try_orbwalk(me, target, dist, now)
end

function H.tick_insec(me, now)
	if not me or not now then
		return
	end
	H.get_es_abilities(me)
	state.active_mode = "INSEC"
	if H.is_ab_in_phase(state.ab.q) or awaiting_drop(now) then return end
	if state.auto_action == "INSEC" then
		local target = state.auto_target
		if not target then return end
		if state.insec.kidnap then return H.advance_kidnap(me, target, now) end
		if state.insec.target then
			if state.insec.target == target then H.after_ally_kick(me, target, now) end
			return
		end
		if not H.is_valid_enemy_hero(target, Entity.GetTeamNum(me)) then return H.fail_auto_kick(target, now, "target_lost") end
		if state.roll.watching or H.is_rolling(me)
			or H.is_self_channelling(me) or H.is_stunned_or_hexed(me) or H.is_silenced(me)
			or now < H.max_cast_lock_until() or now < state.insec.next_order_at then return end
		local cc = H.get_unit_cc_rem(target, now)
		if cc.is_invuln or cc.is_bkb or H.avoid_return(me, target) then return H.fail_auto_kick(target, now, "tower_protected") end
		local mx, my = H.get_xyz(me)
		local tx, ty, tz = H.get_xyz(target)
		if not mx or not tx then return H.fail_auto_kick(target, now, "fog") end
		local dest, kick = H.auto_tower_kick(me, target, now, NPC.GetMana(me) or 0, H.dist2d_xy(mx, my, tx, ty))
		if not dest or not H.send_auto_kick(me, target, dest, kick, tz, now) then
			H.fail_auto_kick(target, now, dest and "order_refused" or "tower_lost")
		end
		return
	end
	if H.review_roll(me, "INSEC", now) then return end
	local prior_target = state.insec.target
	local manual = state.insec.manual_f
	if manual then
		if now > manual.expires or not H.is_valid_enemy_hero(manual.target, Entity.GetTeamNum(me)) then
			state.insec.manual_f = nil
			return
		end
		if not H.is_petrified(manual.target) then
			if now >= manual.confirm_by then
				state.insec.manual_f = nil
				H.trace("insec_aghs_f", NPC.GetUnitName(manual.target), "SKIP", "f_unconfirmed", now)
			end
			return
		end
	end
	local target = manual and manual.target or H.acquire_target(me, state.insec)
	if target and target == state.insec.intercept then return end
	if prior_target and prior_target ~= target then
		state.insec.kicked_target, state.insec.kicked_aghs = nil, false
	end
	if not target then
		H.trace("insec", "none", "SKIP", "no_target", now)
		return
	end
	if H.is_stunned_or_hexed(me) then
		return
	end
	local mx, my = H.get_xyz(me)
	local tx, ty, tz = H.get_xyz(target)
	if not mx or not tx then
		return
	end
	local dist = H.dist2d_xy(mx, my, tx, ty)
	local mana = (NPC and type(NPC.GetMana) == "function") and NPC.GetMana(me) or 0
	local tname = NPC.GetUnitName(target)
	if H.is_self_channelling(me) then
		H.try_use_immediate_buffs(me, target, dist, now, mana, true)
		return
	end
	if state.insec.kicked_target == target and not state.insec.kicked_aghs and now >= state.insec.kicked_at
		and now - state.insec.kicked_at < 0.34 + H.get_ping() and H.is_ability_ready(state.ab.q, mana) then return end
	if not state.frame_in_update and (state.combo.blink or state.combo.blink_entry) then H.update_fight_blink(me, state.active_mode, now) end
	if state.combo.blink then return end
	local close_entry = H.close_blink(target, dist, now)
	local w = state.ab.w
	if state.roll.watching or H.is_ab_in_phase(w) then
		H.try_use_immediate_buffs(me, target, dist, now, mana, false, true, true)
		return
	end
	if H.is_ab_in_phase(state.ab.e) or H.is_ab_in_phase(state.ab.r) or H.is_ab_in_phase(state.ab.f) then
		H.try_use_immediate_buffs(me, target, dist, now, mana, true, false, true)
		return
	end
	if now < H.max_cast_lock_until() or now < state.insec.next_order_at then
		return
	end
	local ping = H.get_ping()
	local q = state.ab.q
	local e = state.ab.e
	local f = state.ab.f
	local q_spec = H.get_q_spec(me, q)
	local reserve = H.offense_reserve()
	local reflect = cfg.reflect_safe and H.is_spell_reflect_active(target)
	local linken = H.is_linkens_protected(target)
	local petrified = NPC and type(NPC.HasModifier) == "function" and H.is_petrified(target) == true
	local f_cost = H.ability_mana(f, 150)
	local q_cost = H.ability_mana(q, 100)
	local can_aghs = cfg.insec_use_aghs
		and H.has_scepter(me)
		and f ~= nil
		and (not (Ability and type(Ability.IsHidden) == "function" and Ability.IsHidden(f)))
		and (not H.is_silenced(me))
		and (not reflect)
		and H.is_ability_ready(f, mana)
		and H.is_ability_ready(q, mana)
		and mana >= (f_cost + q_cost)
	local dest, use_aghs = H.choose_kick(me, target, now, q_spec, can_aghs, petrified, false)
	can_aghs = can_aghs and use_aghs
	if not dest then
		H.trace("insec_q", tname, "SKIP", "unsafe_landing", now)
		return
	end

	if petrified then
		local ins = state.insec
		if ins.kicked_aghs and ins.kicked_target == target and now - ins.kicked_at < 3.2 then return end
		if manual and (manual.ally ~= dest.ally or manual.tower ~= dest.tower or manual.mode ~= cfg.insec_vector) then return end
		if H.is_silenced(me) or not H.is_ability_ready(q, mana) or mana < q_cost then return end
		dest.long = true
		local kick = H.prepare_kick(me, target, dest, q_spec, now, true)
		if kick then
			local sent
			if kick.mode == "unit" then sent = H.order_cast_target(me, q, target, false)
			else sent = H.order_cast_pos(me, q, kick.cast_x, kick.cast_y, tz, false) end
			if sent then
				H.record_insec_destination(target, dest, now, true, false)
				ins.kicked_at, ins.kicked_target, ins.kicked_aghs, ins.manual_f = now, target, true, nil
				ins.next_order_at = now + 0.10
				H.trace("insec_aghs_q", tname, "CAST", dest.label, now)
			end
		elseif not H.is_rooted(me) then
			local x, y = tx - dest.dir_x * 95, ty - dest.dir_y * 95
			if H.insec_floor(x, y, tz) and not H.entry_blocked(me, x, y, false, now) then
				H.order_move_pos(me, x, y, tz)
				ins.next_order_at = now + 0.05
			end
		end
		return
	end

	local cc = H.get_unit_cc_rem(target, now)
	local sil_win = state.insec.kicked_aghs and 3.2 or 1.8
	if cfg.insec_silence_after and not cc.is_invuln and state.insec.kicked_target == target and (now - state.insec.kicked_at) >= 0.15 and (now - state.insec.kicked_at) <= sil_win then
		if (not H.is_silenced(me)) and H.is_ability_ready(e, mana) and (not cc.is_bkb) and cc.silence_rem <= 0.25 then
			local e_spec = H.get_e_spec(me, e)
			local ep = H.combat_pull(me, target, now, cc, reserve)
			local acted, sent = H.execute_e_plan(me, ep, tz, now, "insec_e_after", tname)
			if acted and not sent then state.insec.next_order_at = now + 0.025 return end
			if sent then
				state.insec.cast_lock_until = now + e_spec.cast_point + ping + (ep.need_stone and 0.08 or 0.04)
				state.insec.kicked_target = nil
				state.insec.kicked_aghs = false
				state.insec.next_order_at = now + 0.08
				return
			end
		end
	end

	if cc.is_invuln or cc.is_bkb then
		H.order_move_pos(me, tx - dest.dir_x * 95, ty - dest.dir_y * 95, tz)
		state.insec.next_order_at = now + 0.05
		return
	end

	if dist <= q_spec.search_aoe then
		if (cfg.insec_vector or 0) ~= 3 and H.is_target_in_ally_cc(target) then
			H.trace("insec_q", tname, "SKIP", "ally_cc_hold", now)
			local hold_res = H.try_use_offensive_items(me, target, cc, dist, now, mana, false, nil, nil, false)
			if hold_res then
				if state.orders.last_cast_lock > now then
					state.insec.cast_lock_until = state.orders.last_cast_lock
					state.orders.last_cast_lock = 0
				end
				state.insec.next_order_at = now + 0.05
				return
			end
			H.try_orbwalk(me, target, dist, now)
			return
		end

		if can_aghs then
			local f_rng = K.F_ENEMY_RANGE + H.get_cast_bonus(me) + H.get_hull(target) - 5
			if dist <= f_rng then
				if linken then
					if H.try_pop_linken(me, target, now, mana) then
						state.insec.next_order_at = now + 0.06
						return
					end
				elseif H.order_cast_target(me, f, target, false) then
					state.insec.manual_f = { target = target, ally = dest.ally, tower = dest.tower, mode = cfg.insec_vector,
						confirm_by = now + 0.85 + ping, expires = now + 0.1 + H.ab_val(f, "duration", 2.4) + ping }
					state.insec.cast_lock_until = now + 0.20
					state.insec.next_order_at = now + 0.12
					H.trace("insec_aghs_f", tname, "CAST", dest.label, now)
					return
				end
			elseif not H.is_rooted(me) then
				H.order_move_pos(me, tx, ty, tz)
				state.insec.next_order_at = now + 0.05
				return
			end
			dest = H.calc_insec_destination(me, target, q_spec.unit_dist, now, true)
			H.record_insec_destination(target, dest, now, false, false)
			if not dest then
				H.trace("insec_q", tname, "SKIP", "unsafe_fallback", now)
				return
			end
		end

		if (not H.is_silenced(me)) and H.is_ability_ready(q, mana) then
			local qk = H.calc_q_unit_kick(me, target, dest.x, dest.y, now)
			if qk.ok and (qk.mode == "ground" or not linken) then
				qk = H.prepare_kick(me, target, dest, q_spec, now, true) or { ok = false }
				if qk.ok then H.record_insec_destination(target, dest, now, false, false) end
			end
			if qk.ok and qk.mode == "ground" then
				if H.order_cast_pos(me, q, qk.cast_x, qk.cast_y, tz, false) then
					state.insec.kicked_at = now
					state.insec.kicked_target = target
					state.insec.kicked_aghs = false
					state.insec.next_order_at = now + 0.10
					H.trace("insec_q_ground", tname, "CAST", dest.label, now)
					return
				end
			elseif qk.ok and qk.mode == "unit" then
				if linken then
					if H.try_pop_linken(me, target, now, mana) then
						state.insec.next_order_at = now + 0.06
						return
					end
				elseif not reflect then
					local ux, uy = H.unit_dir(tx - mx, ty - my)
					if (cfg.insec_vector or 0) ~= 3 and not H.score_kick_spot(me, target, dest.ally, tx, ty, tx + ux*q_spec.unit_dist, ty + uy*q_spec.unit_dist) then
						if not H.is_rooted(me) then H.order_move_pos(me, tx - dest.dir_x * 95, ty - dest.dir_y * 95, tz) end
						state.insec.next_order_at = now + 0.05
						return
					end
					if H.order_cast_target(me, q, target, false) then
						state.insec.kicked_at = now
						state.insec.kicked_target = target
						state.insec.kicked_aghs = false
						state.insec.next_order_at = now + 0.10
						H.trace("insec_q_unit", tname, "CAST", dest.label, now)
						return
					end
				end
				H.order_move_pos(me, tx - dest.dir_x * 95, ty - dest.dir_y * 95, tz)
				state.insec.next_order_at = now + 0.05
				return
			elseif qk.mode == "reposition" then
				H.order_move_pos(me, qk.stand_x, qk.stand_y, tz)
				state.insec.next_order_at = now + 0.05
				return
			end
		end

		local off_res = H.try_use_offensive_items(me, target, cc, dist, now, mana, false, dest.dir_x, dest.dir_y, false)
		if off_res then
			if state.orders.last_cast_lock > now then
				state.insec.cast_lock_until = state.orders.last_cast_lock
				state.orders.last_cast_lock = 0
			end
			state.insec.next_order_at = now + 0.05
			return
		end
		H.try_orbwalk(me, target, dist, now)
		return
	end

	if H.is_silenced(me) or not q or Ability.GetLevel(q) <= 0 or mana < q_cost then return end
	local q_now = H.is_ability_ready(q, mana)
	local q_cd = Ability.GetCooldown and Ability.GetCooldown(q) or 0
	if not q_now and (q_cd <= 0 or q_cd > 2.5) then return end
	local ex = tx - dest.dir_x * 95
	local ey = ty - dest.dir_y * 95
	if not close_entry and cfg.items_enable and cfg.insec_use_blink and q_now and dist > 280 and not H.is_muted(me) and not H.is_rooted(me) then
		if (cfg.insec_vector or 0) ~= 3 and H.is_target_in_ally_cc(target) then
			H.trace("insec_blink", tname, "SKIP", "ally_cc_hold", now)
			return
		end
		local blink, bnm = H.find_hero_item(me, "item_blink")
		if H.is_item_ready(me, blink, mana, false) and mana >= H.ability_mana(blink, 0) + q_cost + (can_aghs and f_cost or 0) then
			local br = H.get_blink_range(me, blink)
			local d_ent = H.dist2d_xy(mx, my, ex, ey)
			if d_ent <= (br + 45) then
				local bx, by = ex, ey
				if d_ent > (br - 15) and d_ent > 0.001 then
					local udx, udy = H.unit_dir(ex - mx, ey - my)
					bx = mx + udx * (br - 15)
					by = my + udy * (br - 15)
				end
				local ok_pos = false
				if GridNav and type(GridNav.IsTraversable) == "function" then
					ok_pos = GridNav.IsTraversable(Vector(bx, by, tz)) == true
					if not ok_pos then
						local tdx, tdy, d_t = H.unit_dir(tx - mx, ty - my)
						if d_t > (br - 15) and d_t > 0.001 then
							bx = mx + tdx * (br - 15)
							by = my + tdy * (br - 15)
						else
							bx = tx
							by = ty
						end
						ok_pos = GridNav.IsTraversable(Vector(bx, by, tz)) == true
					end
				end
				if ok_pos and H.order_cast_pos(me, blink, bx, by, tz, false) then
					H.watch_fight_blink(target, bx, by, now, "insec_blink")
					state.insec.next_order_at = now + 0.06
					H.trace(bnm or "item_blink", tname, "CAST", "insec_blink", now)
					return
				end
			end
		end
	end

	if not close_entry and (not H.is_silenced(me)) and (not H.is_rooted(me)) and (not H.is_rolling(me)) and dist > 260 and H.is_ability_ready(w, mana) then
		if (cfg.insec_vector or 0) ~= 3 and H.is_target_in_ally_cc(target) then
			H.trace("insec_w", tname, "SKIP", "ally_cc_hold", now)
			return
		end
		local plan = H.predict_roll_aim(me, target, now, true, reserve)
		local after_w = mana - H.ability_mana(w, 50)
		if plan.ok and after_w >= q_cost and (q_now or q_cd <= plan.t_hit) then
			if can_aghs and after_w < q_cost + f_cost then
				dest = H.calc_insec_destination(me, target, q_spec.unit_dist, now)
				if not dest then return end
			end
			if H.order_cast_pos(me, w, plan.aim_x, plan.aim_y, tz, false) then
				H.start_roll_watch(me, plan.aim_x, plan.aim_y, target, (plan.use_rock and not plan.existing_rock), now, false, plan.use_rock, reserve)
				state.insec.next_order_at = now + 0.08
				H.trace("insec_w", tname, "CAST", dest.label, now)
				return
			end
		end
	end

	if not q_now or H.is_rooted(me) then return end
	H.order_move_pos(me, ex, ey, tz)
	state.insec.next_order_at = now + 0.05
end

function H.has_mag_self_talent(me)
	if not me then
		return false
	end
	if state.ab.r and H.ab_val(state.ab.r, "magnetize_self", 0) > 0 then
		return true
	end
	if NPC and type(NPC.GetAbility) == "function" and Ability and type(Ability.GetLevel) == "function" then
		local t = NPC.GetAbility(me, K.MAG_TALENT_SELF)
		if t and Ability.GetLevel(t) > 0 then
			return true
		end
	end
	return false
end

function H.get_mag_dps(me, target)
	local r = state.ab.r
	local base = 40
	if r and Ability and type(Ability.GetLevel) == "function" then
		local lvl = Ability.GetLevel(r) or 1
		if lvl >= 3 then
			base = 120
		elseif lvl == 2 then
			base = 80
		end
	end
	local dps = H.ab_val(r, "damage_per_second", base)
	local mult = 0.75
	if target and NPC and type(NPC.GetMagicalArmorDamageMultiplier) == "function" then
		local m = NPC.GetMagicalArmorDamageMultiplier(target)
		if type(m) == "number" and m >= 0 then
			mult = m
		end
	end
	return dps * mult
end

local mag_dispels = { "item_manta", "item_lotus_orb", "item_cyclone", "item_wind_waker", "item_guardian_greaves", "item_black_king_bar", "item_disperser" }

function H.mag_dispel_ready(target)
	if not NPC.GetItem or H.is_muted(target) or H.is_stunned_or_hexed(target) then
		return false
	end
	local mana = NPC.GetMana(target) or 0
	for i = 1, #mag_dispels do
		local item = NPC.GetItem(target, mag_dispels[i], true)
		if item and H.is_item_ready(target, item, mana, false) then
			return true
		end
	end
	return false
end

function H.is_mag_refresh_lethal(me, target, cur_rem)
	if not target or cur_rem <= 0 or H.is_debuff_immune(target) then return false end
	if NPC.HasAegis and NPC.HasAegis(target) then return false end
	if NPC.IsKillable and NPC.IsKillable(target) == false then return false end
	local hp = Entity.GetHealth(target) or 0
	local dps = H.get_mag_dps(me, target)
	if hp <= 0 or dps <= 0 then return false end
	local interval = H.ab_val(state.ab.r, "damage_interval", 1)
	local duration = K.MAG_DURATION
	local amp = NPC.GetBaseSpellAmp and NPC.GetBaseSpellAmp(me) or 0
	if amp < -1 or amp > 1 then return false end
	local max_now = math.ceil(cur_rem / interval) * interval * dps * math.max(1, 1 + amp)
	local min_after = math.max(0, math.floor(duration / interval) - 1) * interval * dps * math.min(1, 1 + amp)
	if hp <= max_now or hp > min_after then return false end
	local bars = NPC.GetBarriers and NPC.GetBarriers(target)
	local shield = (bars and bars.magic and bars.magic.current or 0) + (bars and bars.all and bars.all.current or 0)
	local regen = math.max(0, NPC.GetHealthRegen and NPC.GetHealthRegen(target) or 0)
	return hp + shield + regen * duration <= min_after and not H.mag_dispel_ready(target)
end

function H.find_best_mag_stone_pos(me, urgent, all_valid, d_range, urg_n, valid_n, require_lethal, early_min)
	local mx, my, mz = H.get_xyz(me)
	local un = urg_n or #urgent
	local vn = valid_n or #all_valid
	if not mx or un == 0 then
		return nil, nil, nil, 0, 0
	end
	local max_r = d_range - 15
	local cands = state.mag.buf_cands
	if not cands then
		cands = {}
		state.mag.buf_cands = cands
	end
	local cand_n = 0
	local function add_cand(cx, cy, cz)
		local udx, udy, d = H.unit_dir(cx - mx, cy - my)
		local fx, fy = cx, cy
		if d > max_r and d > 0.001 then
			fx = mx + udx * max_r
			fy = my + udy * max_r
		end
		cand_n = cand_n + 1
		local slot = cands[cand_n]
		if slot then
			slot.x = fx
			slot.y = fy
			slot.z = cz or mz or 0
		else
			cands[cand_n] = { x = fx, y = fy, z = cz or mz or 0 }
		end
	end
	for i = 1, un do
		local u = urgent[i]
		add_cand(u.x, u.y, u.z)
		if cfg.mag_spread_group then
			for j = 1, vn do
				local v = all_valid[j]
				if v.ent ~= u.ent and H.dist2d_xy(u.x, u.y, v.x, v.y) <= 1160 then
					add_cand((u.x + v.x) * 0.5, (u.y + v.y) * 0.5, (u.z + v.z) * 0.5)
				end
			end
		end
	end
	local best_x, best_y, best_z = nil, nil, nil
	local best_score = -999999
	local best_u, best_sp, best_lethal, best_source = 0, 0, nil, nil
	local safe_r = K.MAG_SPREAD_SAFE_R
	for c = 1, cand_n do
		local pt = cands[c]
		local dm = H.dist2d_xy(mx, my, pt.x, pt.y)
		if dm <= (d_range - 10) then
			local u_hit = 0
			local u_ok_hit = 0
			local sp_hit = 0
			local lethal, source, first_new = nil, nil, nil
			local closing_window = false
			local score = -0.01 * dm
			local min_margin = safe_r
			for i = 1, un do
				local u = urgent[i]
				local d_u = H.dist2d_xy(pt.x, pt.y, u.x, u.y)
				if d_u <= safe_r then
					u_hit = u_hit + 1
					source = u
					if u.lethal then lethal = u.ent end
					if not u.skip_solo then
						u_ok_hit = u_ok_hit + 1
					end
					if (safe_r - d_u) < min_margin then
						min_margin = safe_r - d_u
					end
					score = score + 100
				end
			end
			if u_hit > 0 then
				for j = 1, vn do
					local v = all_valid[j]
					if not v.is_urgent and (not early_min or (v.mag_rem <= 0 and not v.dispel)) then
						local d_v = H.dist2d_xy(pt.x, pt.y, v.x, v.y)
						if d_v <= safe_r then
							if (safe_r - d_v) < min_margin then
								min_margin = safe_r - d_v
							end
							if v.mag_rem > 0 then
								score = score + 45
							else
								sp_hit = sp_hit + 1
								if early_min then
									local limit = 2 * safe_r
									if H.dist2d_xy(v.px, v.py, source.px, source.py) > limit
										or (first_new and H.dist2d_xy(v.px, v.py, first_new.px, first_new.py) > limit) then
										closing_window = true
									end
									first_new = first_new or v
								end
								score = score + 70
							end
						end
					end
				end
				if (u_ok_hit > 0 or sp_hit > 0) and (not require_lethal or lethal)
					and (not early_min or (sp_hit >= early_min and closing_window)) then
					score = score + min_margin * 0.05
					if score > best_score then
						best_score = score
						best_x = pt.x
						best_y = pt.y
						best_z = pt.z
						best_u = u_hit
						best_sp = sp_hit
						best_lethal, best_source = lethal, source.ent
					end
				end
			end
		end
	end
	return best_x, best_y, best_z, best_u, best_sp, best_lethal, best_source
end

local function mag_applied(ent)
	if not Modifier or not Modifier.GetCreationTime then return nil end
	local mod = NPC.GetModifier(ent, K.MOD_MAGNETIZE)
	if mod then return Modifier.GetCreationTime(mod) end
end

local function mag_same_window(record, ent, rem, now)
	return rem > 0 and now >= record.at and math.abs(now + rem - record.die) < 0.02
		and (not record.born or record.born == mag_applied(ent))
end

local function mag_covered(ent, rem, now, early)
	local mag = state.mag
	local rec = mag.attempts and mag.attempts[ent]
	if not rec then return false end
	if not mag_same_window(rec, ent, rem, now) then
		mag.attempts[ent] = nil
		return false
	end
	local covered = early or now <= rec.until_at
	if covered and cfg.debug_trace and not rec.reported then
		rec.reported = true
		H.trace("mag_refresh", NPC.GetUnitName(ent), "SKIP", rec.at == mag.last_refresh_at and "same_window" or "other_stone", now)
	end
	return covered
end

function H.note_mag_stone(me, x, y, now)
	local mx, my = H.get_xyz(me)
	if not mx or H.dist2d_xy(mx, my, x, y) > H.get_d_range(me, state.ab.d) then return end
	local mag = state.mag
	local last = mag.attempts or {}
	mag.attempts = last
	for ent, rec in pairs(last) do
		if now < rec.at or now >= rec.die or not Entity.IsEntity(ent) then last[ent] = nil end
	end
	local team = Entity.GetTeamNum(me)
	local heroes = H.heroes()
	local radius = math.min(H.ab_val(state.ab.r, "rock_search_radius", 600), H.ab_val(state.ab.r, "rock_explosion_radius", 600))
	local window = K.MAG_REFRESH_BASE + H.get_ping()
	local fresh
	for i = 1, #heroes + 1 do
		local self = i > #heroes
		local u = self and me or heroes[i]
		if (self and H.has_mag_self_talent(me)) or (not self and H.is_valid_enemy_hero(u, team)) then
			local rem = H.get_mag_rem(u, now, true)
			if rem and rem > 0 then
				local tx, ty = H.get_xyz(u)
				local near_end = rem <= window + 0.5
				local rec = { at = now, die = now + rem, born = mag_applied(u), until_at = now + (near_end and rem or window) }
				if tx and H.dist2d_xy(tx, ty, x, y) <= radius then
					last[u] = rec
				elseif near_end then
					if not fresh then fresh = { owner = me, at = now, expires = now + window, x = x, y = y, radius = radius, targets = {} } end
					fresh.targets[u] = rec
				end
			end
		end
	end
	if fresh and state.stones.n > 0 then
		fresh.old = {}
		for i = 1, state.stones.n do
			local old = state.stones.list[i].ent
			if old then fresh.old[old] = true end
		end
	end
	mag.fresh_stones = fresh
end

local function mag_follow_stone(me, now)
	local mag = state.mag
	local fresh = mag.fresh_stones
	if not fresh then return end
	if fresh.owner ~= me or now < fresh.at or now > fresh.expires then
		mag.fresh_stones = nil
		return
	end
	local chain = state.combo.chain
	if not fresh.ent and chain and chain.at == fresh.at then fresh.ent = chain.ent end
	local x, y
	for i = 1, state.stones.n do
		local s = state.stones.list[i]
		if s.ent and ((fresh.ent and s.ent == fresh.ent)
			or (not fresh.ent and not (fresh.old and fresh.old[s.ent]) and now - fresh.at <= K.STONE_PENDING_TTL and H.dist2d_xy(fresh.x, fresh.y, s.x, s.y) <= 90)) then
			x, y, fresh.ent = s.x, s.y, s.ent
			break
		end
	end
	if not x then return end
	for u, rec in pairs(fresh.targets) do
		local alive = Entity.IsEntity(u) and Entity.IsAlive(u) and not Entity.IsDormant(u)
		local rem = alive and H.get_mag_rem(u, now, true)
		if not alive or now >= rec.die or (rem and not mag_same_window(rec, u, rem, now)) then
			fresh.targets[u] = nil
		elseif rem then
			local tx, ty = H.get_xyz(u)
			if tx and H.dist2d_xy(tx, ty, x, y) <= fresh.radius then
				mag.attempts[u] = rec
				fresh.targets[u] = nil
			end
		end
	end
	if not next(fresh.targets) then mag.fresh_stones = nil end
end

function H.try_mag_early(me, now, d_range, valid, n, reserve, refresh_win)
	local min_new = cfg.mag_early_min or 2
	if not cfg.mag_early_spread or not cfg.mag_spread_group or n <= min_new or state.combo.chain
		or H.get_stone_charges(me) <= reserve + 1 or H.is_ab_in_phase(state.ab.q) then
		return false
	end
	local mag = state.mag
	if mag.early_at and now >= mag.early_at and now - mag.early_at < 0.1 then return false end
	local add, source, delay = 0, nil, 1.5
	for i = 1, n do
		local v = valid[i]
		if v.mag_rem <= 0 then
			add = add + 1
		elseif v.mag_rem > refresh_win + 0.5 and not mag_covered(v.ent, v.mag_rem, now, true) and (not source or v.mag_rem < source.mag_rem) then
			source = v
			delay = math.min(delay, v.mag_rem - refresh_win)
		end
	end
	if not source or add < min_new then return false end
	mag.early_at = now
	for i = 1, n do
		local v = valid[i]
		v.px, v.py = H.predict_pos(v.ent, delay, now)
		if not v.px then return false end
		v.dispel = H.mag_dispel_ready(v.ent)
	end
	local early = mag.buf_early or {}
	mag.buf_early = early
	local bx, by, bz, bs, be
	for i = 1, n do
		local v = valid[i]
		if v.mag_rem > refresh_win + 0.5 and not v.dispel and not mag_covered(v.ent, v.mag_rem, now, true) then
			early[1] = v
			local x, y, z, _, sp = H.find_best_mag_stone_pos(me, early, valid, d_range, 1, n, false, min_new)
			if x and (not bs or sp > bs) then
				bx, by, bz, bs, be = x, y, z, sp, v.ent
			end
		end
	end
	early[1] = nil
	if not bx or H.find_stone_near(bx, by, 160, true, now) then return false end
	if H.place_stone(me, bx, by, bz, now, reserve + 1, false) then
		mag.last_refresh_at = now
		H.hud_plan("R", be, bx, by, now, nil, bs)
		H.trace("mag_spread", NPC.GetUnitName(be), "CAST", "early_" .. tostring(bs), now)
		return true
	end
	return false
end

function H.tick_magnetize_mgr(me, in_action, now)
	if not me or not now then
		return false
	end
	H.ensure_es_abilities(me)
	local my_team = Entity.GetTeamNum(me)
	local heroes = H.heroes()
	local ping = H.get_ping()
	local refresh_win = K.MAG_REFRESH_BASE + ping
	local tracked = state.mag.tracked
	local tr_n = 0
	if state.mag.fresh_stones then mag_follow_stone(me, now) end
	local snapshot_only = cfg.mag_mode == 3 or state.block_mag_order or (cfg.mag_mode == 1 and not in_action)
	local all_valid = state.mag.buf_valid
	if not all_valid then
		all_valid = {}
		state.mag.buf_valid = all_valid
	end
	local valid_n = 0
	local mag_enemies = state.mag.buf_mag
	if not mag_enemies then
		mag_enemies = {}
		state.mag.buf_mag = mag_enemies
	end
	local mag_n = 0
	local mx, my, mz = H.get_xyz(me)
	if not mx then
		state.mag.tracked_n = 0
		return false
	end
	for i = 1, #heroes do
		local e = heroes[i]
		if H.is_valid_enemy_hero(e, my_team) then
			local ex, ey, ez = H.get_xyz(e)
			local rem = ex and H.get_mag_rem(e, now, true)
			if rem then
				local rec = state.mag.attempts and state.mag.attempts[e]
				if rec and (rem <= 0 or now < rec.at or math.abs(now + rem - rec.die) >= 0.02) then state.mag.attempts[e] = nil end
				local cc = rem > 0 and H.get_unit_cc_rem(e, now) or nil
				if rem > 0 then
					tr_n = tr_n + 1
					local slot = tracked[tr_n]
					local urg = (rem <= refresh_win)
					if slot then
						slot.ent = e
						slot.rem = rem
						slot.die_at = now + rem
						slot.is_bkb = cc.is_bkb
						slot.urgent = urg
					else
						tracked[tr_n] = { ent = e, rem = rem, die_at = now + rem, is_bkb = cc.is_bkb, urgent = urg }
					end
					mag_n = mag_n + 1
					local ms = mag_enemies[mag_n]
					if ms then
						ms.ent = e
						ms.x = ex
						ms.y = ey
						ms.z = ez or 0
						ms.rem = rem
						ms.is_bkb = cc.is_bkb
						ms.bkb_rem = cc.bkb_rem
						ms.is_invuln = cc.is_invuln
						ms.invuln_rem = cc.invuln_rem
						ms.is_urgent = urg
						ms.skip_solo = false
					else
						mag_enemies[mag_n] = { ent = e, x = ex, y = ey, z = ez or 0, rem = rem, is_bkb = cc.is_bkb, bkb_rem = cc.bkb_rem, is_invuln = cc.is_invuln, invuln_rem = cc.invuln_rem, is_urgent = urg, skip_solo = false }
					end
				end
				if not snapshot_only and (not cc or (not cc.is_bkb and not cc.is_invuln)) then
					valid_n = valid_n + 1
					local vs = all_valid[valid_n]
					if vs then
						vs.ent = e
						vs.x = ex
						vs.y = ey
						vs.z = ez or 0
						vs.mag_rem = rem
						vs.is_urgent = (rem > 0 and rem <= refresh_win)
					else
						all_valid[valid_n] = { ent = e, x = ex, y = ey, z = ez or 0, mag_rem = rem, is_urgent = (rem > 0 and rem <= refresh_win) }
					end
				end
			end
		end
	end
	for i = tr_n + 1, #tracked do
		if tracked[i] then
			tracked[i].ent = nil
		end
	end
	for i = mag_n + 1, #mag_enemies do
		if mag_enemies[i] then
			mag_enemies[i].ent = nil
		end
	end
	for i = valid_n + 1, #all_valid do
		if all_valid[i] then
			all_valid[i].ent = nil
		end
	end
	state.mag.tracked_n = tr_n

	if snapshot_only or (mag_n == 0 and not H.has_mag_self_talent(me)) then
		return false
	end
	if H.is_stunned_or_hexed(me) or H.is_self_channelling(me) or H.is_silenced(me) then
		return false
	end
	if state.roll.watching or H.is_ab_in_phase(state.ab.q) or H.is_ab_in_phase(state.ab.w) or H.is_ab_in_phase(state.ab.e) or H.is_ab_in_phase(state.ab.r) or H.is_ab_in_phase(state.ab.f) then
		return false
	end
	if now < H.max_cast_lock_until() then
		return false
	end
	local usable = 0
	for i = 1, valid_n do
		local v = all_valid[i]
		local cc = v.mag_rem <= 0 and H.get_unit_cc_rem(v.ent, now)
		if (not cc or (not cc.is_bkb and not cc.is_invuln)) and not H.avoid_return(me, v.ent) then
			usable = usable + 1
			if usable ~= i then all_valid[usable], all_valid[i] = v, all_valid[usable] end
		end
	end
	for i = usable + 1, valid_n do all_valid[i].ent = nil end
	valid_n = usable
	local d_range = H.get_d_range(me, state.ab.d)
	local urgent = state.mag.buf_urgent
	if not urgent then
		urgent = {}
		state.mag.buf_urgent = urgent
	end
	local urg_n = 0
	local has_lethal = false
	local reserve = H.offense_reserve()
	local charges = H.get_stone_charges(me)
	if charges < 1 then return false end
	local has_combat = false
	local safe_r = K.MAG_SPREAD_SAFE_R
	for i = 1, mag_n do
		local m = mag_enemies[i]
		if m.is_urgent and not H.avoid_return(me, m.ent) and not mag_covered(m.ent, m.rem, now, false) then
			local can_spread = false
			local spread_max_d = cfg.mag_spread_group and 1160 or safe_r
			for j = 1, valid_n do
				if all_valid[j].ent ~= m.ent and H.dist2d_xy(m.x, m.y, all_valid[j].x, all_valid[j].y) <= spread_max_d then
					can_spread = true
					break
				end
			end
			local bkb_solo_block = m.is_bkb and cfg.mag_skip_bkb and (not m.bkb_rem or m.bkb_rem <= 0 or m.bkb_rem + ping >= m.rem)
			local inv_solo_block = m.is_invuln and m.invuln_rem > (m.rem + 0.4)
			local bkb_block = bkb_solo_block and (not can_spread)
			local inv_block = inv_solo_block and (not can_spread)
			if (not bkb_block) and (not inv_block) and H.dist2d_xy(mx, my, m.x, m.y) <= (d_range + safe_r) then
				m.skip_solo = (bkb_solo_block or inv_solo_block)
				urg_n = urg_n + 1
				urgent[urg_n] = m
				m.lethal = (not m.is_bkb) and (not m.is_invuln) and H.is_mag_refresh_lethal(me, m.ent, m.rem)
				if m.lethal then
					has_lethal = true
				end
				if in_action then
					has_combat = true
				elseif H.dist2d_xy(mx, my, m.x, m.y) <= 950 then
					for h_i = 1, #heroes do
						local h = heroes[h_i]
						if h ~= me and h ~= m.ent and h and Entity.IsEntity(h) and Entity.IsHero(h) and Entity.IsAlive(h) and (not Entity.IsDormant(h)) and (not NPC.IsIllusion(h)) then
							local hx, hy = H.get_xyz(h)
							if hx and H.dist2d_xy(m.x, m.y, hx, hy) <= 1000 then
								has_combat = true
								break
							end
						end
					end
				end
			end
		end
	end
	if H.has_mag_self_talent(me) then
		local self_rem = H.get_mag_rem(me, now, true)
		local rec = state.mag.attempts and state.mag.attempts[me]
		if rec and self_rem and (self_rem <= 0 or now < rec.at or math.abs(now + self_rem - rec.die) >= 0.02) then state.mag.attempts[me] = nil end
		if self_rem and self_rem > 0 and self_rem <= refresh_win and not mag_covered(me, self_rem, now, false) then
			local near_valid = false
			for j = 1, valid_n do
				if H.dist2d_xy(mx, my, all_valid[j].x, all_valid[j].y) <= safe_r then
					near_valid = true
					break
				end
			end
			if near_valid then
				urg_n = urg_n + 1
				local us = state.mag.buf_self
				if us then
					us.ent = me
					us.x = mx
					us.y = my
					us.z = mz or 0
					us.rem = self_rem
					us.is_bkb = false
					us.is_urgent = true
					us.skip_solo = false
				else
					us = { ent = me, x = mx, y = my, z = mz or 0, rem = self_rem, is_bkb = false, is_urgent = true, skip_solo = false }
					state.mag.buf_self = us
				end
				urgent[urg_n] = us
				has_combat = true
			end
		end
	end
	for i = urg_n + 1, #urgent do
		urgent[i] = nil
	end
	if urg_n == 0 then
		if mag_n < 1 or (cfg.mag_mode == 0 and not in_action) then return false end
		return H.try_mag_early(me, now, d_range, all_valid, valid_n, reserve, refresh_win)
	end
	local require_lethal = charges <= reserve or (cfg.mag_mode == 0 and not has_combat)
	if require_lethal and not has_lethal then return false end
	local sx, sy, sz, u_hit, sp_hit, lethal, source = H.find_best_mag_stone_pos(me, urgent, all_valid, d_range, urg_n, valid_n, require_lethal)
	if not sx then return false end
	if H.place_stone(me, sx, sy, sz, now, lethal and 0 or reserve, false) then
		state.mag.last_refresh_at = now
		local id = lethal and (Entity.GetIndex and Entity.GetIndex(lethal) or NPC.GetUnitName(lethal))
		H.hud_plan("R", lethal or source, sx, sy, now, nil, sp_hit)
		H.trace("mag_refresh", tostring(u_hit) .. "+" .. tostring(sp_hit), "CAST", id and ("lethal_" .. tostring(id)) or "refresh", now)
		return true
	end
	return false
end

local holds = {
	modifier_primal_beast_pulverize = "primal_beast_pulverize",
	modifier_pudge_dismember = "pudge_dismember",
	modifier_bane_fiends_grip = "bane_fiends_grip",
	modifier_bane_fiends_grip_cast_illusion = "bane_fiends_grip",
	modifier_shadow_shaman_shackles = "shadow_shaman_shackles",
}

function H.grab_info(ally, team, now)
	local secondary
	for id, name in pairs(holds) do
		if NPC.HasModifier(ally, id) then
			local mod = NPC.GetModifier and NPC.GetModifier(ally, id)
			local die = mod and Modifier and Modifier.GetDieTime and Modifier.GetDieTime(mod)
			local caster = mod and Modifier and Modifier.GetCaster and Modifier.GetCaster(mod)
			local origin = mod and Modifier and Modifier.GetAbility and Modifier.GetAbility(mod)
			if not caster and origin and Entity.IsAbility(origin) and Ability.GetOwner then caster = Ability.GetOwner(origin) end
			local valid = caster and H.is_valid_enemy_hero(caster, team)
			local friendly = caster and Entity.IsEntity(caster) and Entity.GetTeamNum(caster) == team
			local timed = type(die) == "number" and die > 0
			if (not timed or die > now) and not friendly
				and (name ~= "shadow_shaman_shackles" or caster or H.is_stunned_or_hexed(ally)) then
				local illusion = id == "modifier_bane_fiends_grip_cast_illusion"
				local rec = { ally = ally, caster = valid and not illusion and caster or nil, unknown = not caster and not illusion,
					name = name, id = id, rem = timed and (die - now) or nil }
				if not illusion then return rec end
				secondary = rec
			end
		end
	end
	return secondary
end

function H.grab_at_point(me, x, y, now)
	local hs, team = H.heroes(), Entity.GetTeamNum(me)
	for i = 1, #hs do
		local h = hs[i]
		if h ~= me and Entity.IsEntity(h) and Entity.IsAlive(h) and not Entity.IsDormant(h) then
			local hx, hy = H.get_xyz(h)
			if hx and H.dist2d_xy(hx, hy, x, y) <= 135 then
				if Entity.GetTeamNum(h) == team then
					if H.grab_info(h, team, now) or NPC.HasModifier(h, "modifier_legion_commander_duel") then return true end
				else
					local nm = H.get_enemy_channel_info(h, now, true)
					if nm or NPC.HasModifier(h, "modifier_legion_commander_duel") then return true end
					for j = 1, #hs do
						local a = hs[j]
						if a ~= me and Entity.IsEntity(a) and Entity.GetTeamNum(a) == team and Entity.IsAlive(a) and not Entity.IsDormant(a) then
							local hold = H.grab_info(a, team, now)
							if hold and hold.caster == h then return true end
						end
					end
				end
			end
		end
	end
	return false
end

local function effect_caster(ally, id)
	local mod = NPC.GetModifier and NPC.GetModifier(ally, id)
	local caster = mod and Modifier and Modifier.GetCaster and Modifier.GetCaster(mod)
	if not caster then
		local origin = mod and Modifier and Modifier.GetAbility and Modifier.GetAbility(mod)
		if origin and Entity.IsAbility(origin) and Ability.GetOwner then caster = Ability.GetOwner(origin) end
	end
	if caster and Entity.IsEntity(caster) then return caster end
end

function H.hook_status(ally, team, now)
	local s = state.save
	local seen = s.hooks and s.hooks[ally]
	if NPC.HasModifier(ally, "modifier_pudge_meat_hook") then
		local caster = effect_caster(ally, "modifier_pudge_meat_hook")
		if not caster and seen and now >= seen.at and now - seen.at < 0.1 then caster = seen.caster end
		if not caster or not Entity.IsEntity(caster) or Entity.GetTeamNum(caster) == team or not Entity.IsHero(caster) then
			if seen then s.hooks[ally] = nil end
			return "hook_ignore"
		end
		if not seen then
			s.hooks = s.hooks or {}
			seen = {}
			s.hooks[ally] = seen
		end
		local ax, ay = H.get_xyz(ally)
		if ax and seen.x and seen.caster == caster and now > seen.at and now - seen.at < 0.12 then
			local ux, uy, d = H.unit_dir(ax - seen.x, ay - seen.y)
			local speed = d / (now - seen.at)
			if speed > 700 and speed < 3000 then
				seen.vx, seen.vy, seen.sample = ux, uy, now
			end
		elseif seen.caster ~= caster or not seen.at or now < seen.at or now - seen.at > 0.12 then
			seen.sample = nil
		end
		seen.x, seen.y, seen.at, seen.caster = ax, ay, now, caster
		if not H.is_valid_enemy_hero(caster, team) then return "hook_ignore" end
		return "hook_pull", caster
	end
	if seen then
		if now < seen.at or now - seen.at > 0.40 or not Entity.IsEntity(seen.caster) then
			s.hooks[ally] = nil
		elseif H.is_valid_enemy_hero(seen.caster, team) then
			local ax, ay = H.get_xyz(ally)
			local px, py = H.get_xyz(seen.caster)
			if ax and px and H.dist2d_xy(ax, ay, px, py) <= 425 then return "hook_landed", seen.caster end
		end
	end
end

local function movement_risk(ally)
	return NPC.HasModifier(ally, "modifier_bloodseeker_rupture")
		or NPC.HasModifier(ally, "modifier_winter_wyvern_winters_curse_aura")
		or NPC.HasModifier(ally, "modifier_dark_willow_cursed_crown")
		or NPC.HasModifier(ally, "modifier_venomancer_noxious_plague_primary")
		or NPC.HasModifier(ally, "modifier_venomancer_noxious_plague_contagious")
end

local function area_info(mod, team, ax, ay)
	if not mod or not Modifier.GetAuraOwner or not Modifier.IsCurrentlyInAuraRange
		or not Modifier.IsCurrentlyInAuraRange(mod) then return end
	local owner = Modifier.GetAuraOwner(mod)
	if not owner or not Entity.IsEntity(owner) or Entity.IsDormant(owner) then return end
	local other = Entity.GetTeamNum(owner)
	if other == team or (other ~= 2 and other ~= 3) then return end
	local name = Modifier.GetName(mod)
	if (K.SAVE_AREA[name] == "hero") ~= Entity.IsHero(owner) then return end
	local x, y = H.get_xyz(owner)
	if not x then return end
	local radius = Modifier.GetAuraRadius and Modifier.GetAuraRadius(mod) or 0
	if radius < 100 then
		local spell = Modifier.GetAbility and Modifier.GetAbility(mod)
		if not spell or not Entity.IsAbility(spell) then return end
		radius = H.ab_val(spell, "radius", 0)
		if radius < 100 and name == "modifier_doom_bringer_doom_aura_enemy" then
			radius = H.ab_val(spell, "scepter_aura_radius", 0)
		end
	end
	if radius < 100 or radius > 1600 or H.dist2d_xy(ax, ay, x, y) > radius then return end
	return x, y, radius
end

local function field_clear(cc, team, ax, ay, x, y)
	if not cc.area then return false end
	local active
	for i = 0, cc.extra_fields and #cc.extra_fields or 0 do
		local mod = i == 0 and cc.area or cc.extra_fields[i]
		local zx, zy, radius = area_info(mod, team, ax, ay)
		if zx then
			if x and (H.dist2d_xy(x, y, zx, zy) <= radius + 80
				or (x - ax)*(ax - zx) + (y - ay)*(ay - zy) < 0) then return false, true end
			active = mod
		end
	end
	return active
end

local function taunt_info(ally, team, now)
	local mod
	if NPC.HasModifier(ally, "modifier_axe_berserkers_call") then mod = "modifier_axe_berserkers_call"
	elseif NPC.HasModifier(ally, "modifier_huskar_life_break_taunt") then mod = "modifier_huskar_life_break_taunt" end
	if not mod then return end
	local caster = effect_caster(ally, mod)
	local die = H.observed_end(ally, mod)
	if caster and H.is_valid_enemy_hero(caster, team) and die and die - now >= 0.48 then return caster, die - now end
end

function H.pull_landing(me, ally, now, threat, strict, cause)
	local mx, my, mz = H.get_xyz(me)
	local ax, ay = H.get_xyz(ally)
	if not mx or not ax or H.target_in_zone(me) or H.is_self_channelling(ally) then return end
	local dx, dy, d = H.unit_dir(ax - mx, ay - my)
	if d <= (strict and 235 or 105) then return end
	local x, y = mx + 100*dx, my + 100*dy
	if H.entry_blocked(ally, x, y, false, now) or H.entry_blocked(ally, x, y, true, now)
		or (GridNav and GridNav.IsTraversable and not H.insec_floor(x, y, mz)) then return end
	local team = Entity.GetTeamNum(me)
	if Towers and Towers.GetAll then
		local towers = Towers.GetAll() or {}
		for i = 1, #towers do
			local tw = towers[i]
			if Entity.IsEntity(tw) and Entity.IsAlive(tw) and not Entity.IsDormant(tw) and Entity.GetTeamNum(tw) ~= team then
				local tx, ty = H.get_xyz(tw)
				local r = math.max(700, NPC.GetAttackRange(tw) or 0) + H.get_hull(ally)
				if tx and H.dist2d_xy(x, y, tx, ty) < r and H.dist2d_xy(x, y, tx, ty) < H.dist2d_xy(ax, ay, tx, ty) + 100 then return end
			end
		end
	end
	if strict then
		local field = cause == "area_escape"
		local active, unsafe = field_clear(H.get_unit_cc_rem(ally, now), team, ax, ay, x, y)
		if unsafe or (field and not active) then return end
		if H.get_unit_cc_rem(me, now).area then return end
		if cause == "taunt_escape" then
			local caster, rem = taunt_info(ally, team, now)
			if not caster then return end
			local tx, ty = H.get_xyz(caster)
			if not tx then return end
			local es = H.get_e_spec(me, state.ab.e)
			local back = math.max(0, rem - es.cast_point - (d - 100)/es.ally_speed - H.get_ping())
			local reach = math.max(300, (NPC.GetAttackRange(caster) or 150) + H.get_hull(ally) + 60)
			if H.dist2d_xy(x, y, tx, ty) < reach + back * (NPC.GetMoveSpeed(ally) or 320) then return end
		end
		local hs = H.heroes()
		local start, finish, before, after = 0, 0, math.huge, math.huge
		for i = 1, #hs do
			local enemy = hs[i]
			if H.is_valid_enemy_hero(enemy, team) then
				local ex, ey = H.get_xyz(enemy)
				if ex then
					local old, new = H.dist2d_xy(ax, ay, ex, ey), H.dist2d_xy(x, y, ex, ey)
					if old <= 550 then start = start + 1 end
					if new <= 550 then finish = finish + 1 end
					before, after = math.min(before, old), math.min(after, new)
				end
			end
		end
		if finish > start or after < 300 then return end
		if threat then
			local px, py = H.get_xyz(threat)
			local avoid = 365
			if cause == "hook_pull" or cause == "hook_landed" then
				avoid = math.max(300, (NPC.GetAttackRange(threat) or 150) + H.get_hull(ally) + 75)
			end
			if not px or H.dist2d_xy(x, y, px, py) < math.max(avoid, H.dist2d_xy(ax, ay, px, py) + 100) then return end
			if after + 50 < before then return end
		elseif field then
			if after < math.min(600, before) or after < 400 then return end
		elseif after < before + 120 or (before > 600 and not (cause == "long_control" and state.save.pressure
			and state.save.pressure[ally] and state.save.pressure[ally].focus > 0)) then return end
	end
	return x, y
end

local function pressure_sample(ally, hp, now)
	local s = state.save
	s.pressure = s.pressure or {}
	local r = s.pressure[ally]
	local maximum = Entity.GetMaxHealth(ally)
	if not r or now < r.at or now - r.at > 0.35 or maximum ~= r.maximum then
		r = { peak = hp, start = now, maximum = maximum }
		s.pressure[ally] = r
	elseif now - r.start >= 0.25 then
		r.previous, r.expiry = r.peak, r.start + 0.50
		r.peak, r.start = hp, now
	end
	r.peak, r.at, r.hp = math.max(hp, r.peak), now, hp
	r.loss = math.max(r.peak, r.expiry and now < r.expiry and r.previous or hp) - hp
	return r
end

local function aimed_attack(enemy, ally, now, r, ax, ay, ex, ey, d)
	local shot = state.save.shots and state.save.shots[enemy]
	if shot and now >= shot.at and now - shot.at <= 0.60 then return shot.ally == ally end
	if r.loss < 0.025 or not NPC.IsAttacking or not NPC.IsAttacking(enemy) or not Entity.GetForwardPosition
		or (NPC.IsRanged and NPC.IsRanged(enemy)) or H.is_disarmed(enemy) or d <= 1 then return false end
	local reach = (NPC.GetAttackRange(enemy) or 150) + (NPC.GetAttackRangeBonus and NPC.GetAttackRangeBonus(enemy) or 0)
	if d > reach + H.get_hull(enemy) + H.get_hull(ally) then return false end
	local p = Entity.GetForwardPosition(enemy, 100)
	return p and p.x and p.y and (p.x-ex)*(ax-ex) + (p.y-ey)*(ay-ey) >= 95*d
end

function H.focused_ally(me, enemy, now)
	if not me or not enemy or not now then return end
	local team = Entity.GetTeamNum(me)
	if not H.is_valid_enemy_hero(enemy, team) then return end
	local ex, ey = H.get_xyz(enemy)
	if not ex then return end
	local hs = H.heroes()
	for i = 1, #hs do
		local a = hs[i]
		if a ~= me and a ~= enemy and Entity.IsEntity(a) and Entity.GetTeamNum(a) == team and Entity.IsAlive(a)
			and not Entity.IsDormant(a) and not NPC.IsIllusion(a) then
			local ax, ay = H.get_xyz(a)
			local d = ax and H.dist2d_xy(ax, ay, ex, ey)
			if d and d <= 1000 then
				local hp = H.get_hp_pct(a)
				local r = pressure_sample(a, hp, now)
				if aimed_attack(enemy, a, now, r, ax, ay, ex, ey, d) and not H.is_petrified(a)
					and not H.get_unit_cc_rem(a, now).is_invuln then
					if hp < 0.55 or r.loss >= 0.10 then return a end
					if state.save.shots then
						for src, shot in pairs(state.save.shots) do
							if src ~= enemy and shot.ally == a and now >= shot.at and now - shot.at <= 0.60
								and H.is_valid_enemy_hero(src, team) then return a end
						end
					end
				end
			end
		end
	end
end

local function control_log(ally, cc, r, why, now)
	if not cfg.debug_trace or not cfg.save_auto or state.active_mode then return end
	if r.log_reason == why and now >= r.log_at and now - r.log_at < 1.5 then return end
	r.log_reason, r.log_at = why, now
	local me = Heroes.GetLocal()
	if not me then return end
	local ax, ay = H.get_xyz(ally)
	local mx, my = H.get_xyz(me)
	local d = mx and ax and H.dist2d_xy(mx, my, ax, ay) or -1
	local e, f = state.ab.e, NPC.GetAbility(me, K.AB_F)
	local mana = NPC.GetMana(me) or 0
	local ok_e = H.is_ability_ready(e, mana) and (not Ability.GetCooldown or (Ability.GetCooldown(e) or 0) <= 0)
	local ok_f = cfg.save_allow_aghs and H.has_scepter(me) and H.is_ability_ready(f, mana)
		and (not Ability.IsHidden or not Ability.IsHidden(f)) and (not Ability.GetCooldown or (Ability.GetCooldown(f) or 0) <= 0)
	H.trace("save_control", NPC.GetUnitName(ally), "SKIP", why, now,
		string.format(" source=%s hp_pct=%.1f loss_pct=%.1f focus=%d range=%.0f hex=%.2f stun=%.2f e_ready=%d f_ready=%d",
			cc.rescue_id or cc.pending_id or "unknown", r.hp*100, r.loss*100, r.focus or 0, d,
			cc.hex_rem or 0, cc.stun_rem or 0, ok_e and 1 or 0, ok_f and 1 or 0))
end

function H.get_ally_danger(ally, my_team, now)
	if not ally or not Entity.IsEntity(ally) or not Entity.IsAlive(ally) then
		return 0, false, "none"
	end
	local is_duel = false
	if NPC and type(NPC.HasModifier) == "function" then
		is_duel = (NPC.HasModifier(ally, "modifier_legion_commander_duel") == true)
		if is_duel then
			return 3, true, "modifier_legion_commander_duel"
		end
		if H.is_petrified(ally) == true then
			local fx_p, fy_p = H.get_fountain_pos(my_team)
			if not H.is_on_own_fountain(ally, my_team, fx_p, fy_p) then
				local ax_p, ay_p = H.get_xyz(ally)
				local enemy_near = false
				if ax_p then
					local hs = H.heroes()
					for i = 1, #hs do
						local e = hs[i]
						if H.is_valid_enemy_hero(e, my_team) then
							local ex, ey = H.get_xyz(e)
							if ex and H.dist2d_xy(ax_p, ay_p, ex, ey) <= 950 then
								enemy_near = true
								break
							end
						end
					end
				end
				if enemy_near or H.get_hp_pct(ally) < 0.75 then
					return 2, false, "petrified_extract"
				end
			end
		end
		local hold = H.grab_info(ally, my_team, now)
		if hold then return 3, false, hold.id end
		for mod_name in pairs(K.AUTO_SAVE_CRITICAL_MODS) do
			if not holds[mod_name] and NPC.HasModifier(ally, mod_name) == true then
				return 3, is_duel, mod_name
			end
		end
		local hook = H.hook_status(ally, my_team, now)
		if hook == "hook_ignore" then return 0, false, hook end
		if hook then return 2, false, hook end
	end
	local hp_pct = H.get_hp_pct(ally)
	local cc = H.get_unit_cc_rem(ally, now)
	local ax, ay = H.get_xyz(ally)
	local fx, fy = H.get_fountain_pos(my_team)
	local r = pressure_sample(ally, hp_pct, now)
	local rem = cc.rescue_rem
	r.focus, r.emergency_at = 0, nil
	local enemy_near_600 = false
	local enemy_near_650 = false
	if ax then
		local heroes = H.heroes()
		for i = 1, #heroes do
			local e = heroes[i]
			if H.is_valid_enemy_hero(e, my_team) then
				local ex, ey = H.get_xyz(e)
				if ex then
					local d = H.dist2d_xy(ax, ay, ex, ey)
					if rem and d <= 1000 and aimed_attack(e, ally, now, r, ax, ay, ex, ey, d) then r.focus = r.focus + 1 end
					if d <= 600 then
						enemy_near_600 = true
						enemy_near_650 = true
						if not rem then break end
					elseif d <= 650 then
						enemy_near_650 = true
					end
				end
			end
		end
	end
	if ax and hp_pct < 0.75 and not H.is_on_own_fountain(ally, my_team, fx, fy) then
		if cc.area and hp_pct < 0.55 then
			local area = field_clear(cc, my_team, ax, ay)
			if area then
				cc.area_id = Modifier.GetName(area)
				return 2, false, "area_escape"
			end
		end
		if enemy_near_600 and hp_pct < 0.55 and taunt_info(ally, my_team, now) then
			return 2, false, "taunt_escape"
		end
	end
	if rem or cc.control_pending then
		local why
		if not rem then why = cc.control_pending
		elseif not ax or H.is_on_own_fountain(ally, my_team, fx, fy) or cc.is_invuln or H.is_self_channelling(ally) then why = "control_safe"
		elseif not enemy_near_600 and r.focus == 0 then why = "control_no_enemy"
		elseif rem < 0.45 + H.get_ping() then why = "control_short"
		else
			local pressure = r.focus >= 2 or r.loss >= 0.14 or (r.focus >= 1 and r.loss >= 0.06)
			local emergency = hp_pct < 0.22 or (hp_pct < 0.45 and (pressure or r.focus >= 1))
				or (r.loss >= 0.12 and r.loss * math.min(rem * 2, 2.5) >= hp_pct)
			local normal = rem >= 0.85 and (hp_pct < 0.55 or (hp_pct < 0.75 and rem >= 1.5))
			if not (normal or pressure or emergency) then why = "control_low_threat"
			elseif movement_risk(ally) then why = "control_move_risk"
			elseif H.ally_pull_locked(ally, cc) and not emergency then why = "control_locked"
			else
				if emergency then r.emergency_at = now end
				return 2, false, "long_control"
			end
		end
		control_log(ally, cc, r, why, now)
		return 1, false, "cc_or_low"
	end
	if hp_pct < 0.22 and cc.is_immobile and enemy_near_600 and (not H.is_on_own_fountain(ally, my_team, fx, fy)) then
		return 2, false, "low_immobile"
	end
	if cc.is_immobile or (hp_pct < 0.45 and enemy_near_650) then
		return 1, false, "cc_or_low"
	end
	return 0, false, "safe"
end

function H.calc_ally_safe_dest(ally, my_team)
	local fx, fy = H.get_fountain_pos(my_team)
	local ax, ay = H.get_xyz(ally)
	if not ax then
		return fx, fy
	end
	local fdx, fdy = H.unit_dir(fx - ax, fy - ay)
	if fdx == 0 and fdy == 0 then
		return fx, fy
	end
	local sum_x, sum_y, cnt = 0, 0, 0
	local heroes = H.heroes()
	for i = 1, #heroes do
		local e = heroes[i]
		if H.is_valid_enemy_hero(e, my_team) then
			local ex, ey = H.get_xyz(e)
			if ex and H.dist2d_xy(ax, ay, ex, ey) <= 900 then
				sum_x = sum_x + ex
				sum_y = sum_y + ey
				cnt = cnt + 1
			end
		end
	end
	if cnt > 0 then
		local cx, cy = sum_x / cnt, sum_y / cnt
		local edx, edy = H.unit_dir(cx - ax, cy - ay)
		local dot = edx * fdx + edy * fdy
		if dot > 0.75 then
			local px, py = -fdy, fdx
			local edot_p = edx * px + edy * py
			if edot_p > 0 then
				px, py = fdy, -fdx
			end
			return ax + (fdx * 0.55 + px * 0.83) * 800, ay + (fdy * 0.55 + py * 0.83) * 800
		end
	end
	return fx, fy
end

function H.is_es_safer_than_ally(me, ally, my_team)
	local mx, my = H.get_xyz(me)
	local ax, ay = H.get_xyz(ally)
	if not mx or not ax then
		return false
	end
	local e_me, e_ally = 0, 0
	local heroes = H.heroes()
	for i = 1, #heroes do
		local e = heroes[i]
		if H.is_valid_enemy_hero(e, my_team) then
			local ex, ey = H.get_xyz(e)
			if ex then
				if H.dist2d_xy(mx, my, ex, ey) <= 550 then e_me = e_me + 1 end
				if H.dist2d_xy(ax, ay, ex, ey) <= 550 then e_ally = e_ally + 1 end
			end
		end
	end
	if e_me > e_ally then
		return false
	end
	if e_me < e_ally then
		return true
	end
	local fx, fy = H.get_fountain_pos(my_team)
	return (H.dist2d_xy(mx, my, fx, fy) + 80) < H.dist2d_xy(ax, ay, fx, fy)
end

function H.ally_pull_locked(ally, cc)
	if movement_risk(ally) then return true end
	if H.has_state_safe(ally, "MODIFIER_STATE_CANNOT_BE_MOTION_CONTROLLED") or NPC.HasModifier(ally, "modifier_primal_beast_pulverize") then return true end
	if cc.is_invuln or cc.root_rem > 0 or H.is_rooted(ally) or H.has_state_safe(ally, "MODIFIER_STATE_TETHERED") then return true end
	if H.target_in_zone(ally) or NPC.HasModifier(ally, "modifier_batrider_flaming_lasso")
		or NPC.HasModifier(ally, "modifier_legion_commander_duel")
		or NPC.HasModifier(ally, "modifier_mars_arena_of_blood_leash") then return true end
	for name in pairs(K.ROOT_LEASH_MODS) do
		if NPC.HasModifier(ally, name) then return true end
	end
	return false
end

function H.suggest_peel(me, ally, heroes, now)
	if cfg.hud_detail ~= 2 or not cfg.draw_enable or not cfg.save_allow_q or H.is_silenced(me) or H.get_hp_pct(ally) < 0.55
		or not NPC.IsAttacking or not NPC.IsAttacking(ally) or not H.is_ability_ready(state.ab.q, NPC.GetMana(me)) then return false end
	local mx, my = H.get_xyz(me)
	local ax, ay = H.get_xyz(ally)
	local team = Entity.GetTeamNum(me)
	local q = H.get_q_spec(me, state.ab.q)
	local enemy, ex, ey, near = nil, nil, nil, 320
	for i = 1, #heroes do
		local e = heroes[i]
		if H.is_valid_enemy_hero(e, team) then
			local x, y = H.get_xyz(e)
			if x then
				local dist = H.dist2d_xy(ax, ay, x, y)
				if dist < near then enemy, ex, ey, near = e, x, y, dist end
			end
		end
	end
	if not enemy or near < 1 then return false end
	if H.is_target_in_ally_cc(enemy) then return false end
	local cc = H.get_unit_cc_rem(enemy, now)
	local dist = H.dist2d_xy(mx, my, ex, ey)
	if cc.is_invuln or cc.is_bkb or cc.hard_cc_rem > 0 or dist > q.search_aoe
		or H.has_closer_kickable_or_stone(me, enemy, dist, now) then return false end
	local plan = H.calc_q_unit_kick(me, enemy, ex + ex - ax, ey + ey - ay, now)
	if not plan.ok or plan.mode ~= "ground" then return false end
	local lx, ly = plan.land_x, plan.land_y
	local range = NPC.GetAttackRange and NPC.GetAttackRange(enemy) or 150
	if H.dist2d_xy(ax, ay, lx, ly) < math.max(500, range + 150) then return false end
	for i = 1, #heroes do
		local h = heroes[i]
		if h ~= me and h ~= enemy and h ~= ally and h and Entity.IsEntity(h) and Entity.IsAlive(h) and not Entity.IsDormant(h) and not NPC.IsIllusion(h) then
			local x, y = H.get_xyz(h)
			if x and ((Entity.GetTeamNum(h) == team and H.dist2d_xy(x, y, lx, ly) < 400)
				or (Entity.GetTeamNum(h) ~= team and H.dist2d_xy(x, y, ax, ay) < 400)) then return false end
		end
	end
	H.hud_plan("Q", enemy, lx, ly, now, ally)
	return true
end

function H.preview_peel(me, now)
	if cfg.hud_detail ~= 2 or not cfg.draw_enable or not cfg.save_allow_q or state.active_mode
		or state.roll.watching or H.is_stunned_or_hexed(me) or H.is_self_channelling(me) then return end
	local cursor = Input.GetWorldCursorPos()
	if not cursor or not cursor.x then return end
	local heroes, team, best, closest = H.heroes(), Entity.GetTeamNum(me), nil, 145
	for i = 1, #heroes do
		local a = heroes[i]
		if a ~= me and a and Entity.IsEntity(a) and Entity.IsAlive(a) and Entity.IsHero(a)
			and not Entity.IsDormant(a) and not NPC.IsIllusion(a) then
			local x, y = H.get_xyz(a)
			local dist = x and H.dist2d_xy(cursor.x, cursor.y, x, y)
			if dist and dist < closest then best, closest = a, dist end
		end
	end
	if not best or Entity.GetTeamNum(best) ~= team or H.get_ally_danger(best, team, now) ~= 0 then return end
	H.ensure_es_abilities(me)
	return H.suggest_peel(me, best, heroes, now)
end

do
	local function unavailable(ally, spell, now)
		local pending = state.save.failures
		local failure = pending and pending[spell]
		return failure and failure.target == ally and now >= failure.at and now < failure.retry
	end

	local function failed(ally, spell, now)
		local failures = state.save.failures or {}
		state.save.failures = failures
		local prev = failures[spell]
		local again = prev and prev.target == ally and now >= prev.at and now - prev.at < 0.90
		failures[spell] = { target = ally, at = now, retry = now + (again and 1.65 or 0.30) + H.get_ping() }
	end

	local function save_ready(ab, mana, cost)
		return H.is_ability_ready(ab, mana) and not H.is_ab_in_phase(ab)
			and (not Ability.GetCooldown or (Ability.GetCooldown(ab) or 0) <= 0)
			and mana >= H.ability_mana(ab, cost)
	end

	local function note(ally, action, result, why, now, dist, duel, statue)
		if not cfg.debug_trace then return end
		H.trace(action, NPC.GetUnitName(ally), result, why, now, string.format(" range=%.0f duel=%d statue=%d",
			dist, duel and 1 or 0, statue and 1 or 0))
	end

	function H.save_approach(me, ally, x, y, z, now)
		local s = state.save
		if H.is_rooted(me) or H.target_in_zone(ally) or H.has_state_safe(me, "MODIFIER_STATE_TETHERED") then return false end
		local mx, my = H.get_xyz(me)
		if not mx or H.dist2d_xy(mx, my, x, y) < 14 then return false end
		if s.walk_to == ally and now >= s.walk_at and now - s.walk_at < 0.18
			and H.dist2d_xy(x, y, s.walk_x, s.walk_y) < 55 then return false end
		if GridNav and GridNav.IsTraversable and not H.insec_floor(x, y, z) then return false end
		if not H.order_move_pos(me, x, y, z) then return false end
		s.walk_to, s.walk_at, s.walk_x, s.walk_y = ally, now, x, y
		s.walk_serial, s.walk_revision = state.orders.serial, state.orders.revision or 0
		return true
	end

	function H.end_hook_approach(me, now)
		local s, ord = state.save, state.orders
		local a = s.walk_to
		if not a then return end
		if s.walk_serial ~= ord.serial or s.walk_revision ~= (ord.revision or 0) or not Entity.IsEntity(a)
			or not Entity.IsAlive(a) or now < s.walk_at or now - s.walk_at > 0.85 then
			s.walk_to = nil
			return
		end
		if not NPC.HasModifier(a, "modifier_pudge_meat_hook") or H.is_self_channelling(me) or H.is_rolling(me)
			or H.is_ab_in_phase(state.ab.e) or H.is_ab_in_phase(state.ab.q) or H.is_ab_in_phase(state.ab.f)
			or H.is_ab_in_phase(state.ab.w) or H.is_ab_in_phase(state.ab.r) then return end
		if H.order_stop(me) then
			s.walk_to = nil
			H.trace("save_cancel", NPC.GetUnitName(a), "CAST", "hook_approach", now)
		end
	end

	local function hook_projection(ally, caster, now, mx, my, ax, ay, ping)
		local px, py = H.get_xyz(caster)
		if not px then return end
		local dx, dy, gap = H.unit_dir(px - ax, py - ay)
		local seen = state.save.hooks[ally]
		if seen and seen.sample and now >= seen.sample and now - seen.sample < 0.07 then
			dx, dy = seen.vx, seen.vy
		end
		local hook = NPC.GetAbility(caster, "pudge_meat_hook")
		local speed = H.ab_val(hook, "hook_speed", 1600)
		local travel = math.min(gap, speed * (0.075 + ping))
		return H.dist2d_xy(mx, my, ax + dx*travel, ay + dy*travel)
	end

	function H.watch_save_e(me, now, blocked)
		local s, ord = state.save, state.orders
		local fx = s.watch
		if not fx then return end
		local e, a = fx.ability, fx.target
		if fx.serial ~= ord.serial or fx.revision ~= (ord.revision or 0) or now < fx.at or now > fx.check_until + 0.55
			or me ~= fx.actor or e ~= state.ab.e or not Entity.IsAbility(e) or H.is_self_channelling(me)
			or H.is_rolling(me) or H.is_ab_in_phase(state.ab.q) or H.is_ab_in_phase(state.ab.w)
			or H.is_ab_in_phase(state.ab.r) or H.is_ab_in_phase(state.ab.f) then
			s.watch = nil
			return
		end
		local alive = Entity.IsEntity(a) and Entity.IsAlive(a) and not Entity.IsDormant(a)
		local name = alive and NPC.GetUnitName(a) or "lost"
		local used = (Ability.GetCooldown and (Ability.GetCooldown(e) or 0) > 0)
			or (alive and NPC.HasModifier(a, "modifier_earth_spirit_geomagnetic_grip"))
			or (fx.phase and fx.mana - (NPC.GetMana(me) or fx.mana) >= H.ability_mana(e,75)*0.75)
		if used then
			fx.used, s.watch = true, nil
			H.trace("save_check", name, "OBS", "pull_cast_observed", now)
			return
		end
		if H.is_ab_in_phase(e) then
			if not fx.phase then H.trace("save_check", name, "OBS", "pull_phase", now) end
			fx.phase = true
			return
		end
		if blocked or now <= fx.at then return end
		local mx, my = H.get_xyz(me)
		local ax, ay
		if alive then ax, ay = H.get_xyz(a) end
		local d = mx and ax and H.dist2d_xy(mx, my, ax, ay)
		local why
		if not d then why = "pull_target_lost"
		elseif d > fx.limit then why = "pull_out_of_range"
		elseif now >= fx.check_until then why = "pull_timeout"
		elseif fx.hooked and not NPC.HasModifier(a, "modifier_pudge_meat_hook") and not H.hook_status(a, Entity.GetTeamNum(me), now) then
			why = "hook_ended"
		end
		if not why then return end
		local resumed = ord.grip_move == fx and fx.move_pos and now <= fx.move_until + 0.12 and not state.active_mode
			and H.issue_order(me, Enum.UnitOrder.DOTA_UNIT_ORDER_MOVE_TO_POSITION, nil, fx.move_pos, nil, false, false)
		if not resumed and not H.order_stop(me) then return end
		s.watch = nil
		if ord.grip_move == fx then ord.grip_move = nil end
		if s.effect == fx then s.effect = nil end
		s.next_order_at = now + 0.04
		if alive then failed(a, "E", now) end
		if cfg.debug_trace then
			H.trace("save_cancel", name, "CAST", why, now, string.format(" action=%s range=%.0f limit=%.0f elapsed=%.3f",
				resumed and "move" or "stop", d or -1, fx.limit, now - fx.at))
		end
	end

	local function duel_opponent(ally, team, ax, ay)
		local mod = NPC.GetModifier and NPC.GetModifier(ally, "modifier_legion_commander_duel")
		local caster = mod and Modifier and Modifier.GetCaster and Modifier.GetCaster(mod)
		if caster and H.is_valid_enemy_hero(caster, team) then return caster end
		local best, dist = nil, 650
		local heroes = H.heroes()
		for i = 1, #heroes do
			local h = heroes[i]
			if H.is_valid_enemy_hero(h, team) and NPC.HasModifier(h, "modifier_legion_commander_duel") then
				local x, y = H.get_xyz(h)
				local d = x and H.dist2d_xy(ax, ay, x, y)
				if d and d < dist then best, dist = h, d end
			end
		end
		return best
	end

	local function rescue_position(ally, team, ax, ay, x, y, z, now, statue)
		if x and (H.entry_blocked(ally, x, y, true, now) or H.entry_blocked(ally, x, y, false, now)
			or (GridNav and GridNav.IsTraversable and not H.insec_floor(x, y, z))) then return false end
		local tower = false
		local towers = Towers and Towers.GetAll and Towers.GetAll()
		for i = 1, towers and #towers or 0 do
			local tw = towers[i]
			if Entity.IsEntity(tw) and Entity.IsAlive(tw) and not Entity.IsDormant(tw) and Entity.GetTeamNum(tw) ~= team then
				local tx, ty = H.get_xyz(tw)
				local r = math.max(700, NPC.GetAttackRange(tw) or 0) + H.get_hull(ally) + 32
				if tx then
					if x and H.dist2d_xy(x, y, tx, ty) <= r then return false end
					if H.dist2d_xy(ax, ay, tx, ty) <= r then tower = true end
				end
			end
		end
		local hs = H.heroes()
		local before, after, helpers, support = 0, 0, 0, 0
		local old, new = math.huge, math.huge
		for i = 1, #hs do
			local h = hs[i]
			if h ~= ally and h and Entity.IsEntity(h) and Entity.IsAlive(h) and not Entity.IsDormant(h) and not NPC.IsIllusion(h) then
				local hx, hy = H.get_xyz(h)
				if hx then
					local d = H.dist2d_xy(ax, ay, hx, hy)
					local finish = x and H.dist2d_xy(x, y, hx, hy)
					if Entity.GetTeamNum(h) == team then
						if d <= 650 then helpers = helpers + 1 end
						if finish and finish <= 650 then support = support + 1 end
					elseif H.is_valid_enemy_hero(h, team) then
						local reach = math.max(550, (NPC.GetAttackRange(h) or 150) + 110)
						if d <= reach then before = before + 1 end
						old = math.min(old, d)
						if finish then
							if finish <= reach then after = after + 1 end
							new = math.min(new, finish)
						end
					end
				end
			end
		end
		local cc = H.get_unit_cc_rem(ally, now)
		local active, unsafe = field_clear(cc, team, ax, ay, x, y)
		if not x then return tower or before > 0 or old <= 700 or H.target_in_zone(ally) or active end
		if unsafe or new < 330 or after > before or new < math.min(old, 650) then return false end
		if after > 0 and (support < helpers or (before == after and new < old + 150)) then return false end
		if statue and not tower and not active and not H.target_in_zone(ally) and before == after and new < old + 150 then return false end
		return true
	end

	local function statue_left(ally, now)
		local die = H.observed_end(ally, K.MOD_PETRIFY) or H.observed_end(ally, K.MOD_PETRIFY_ALT)
		local saved = state.save.shield
		if not die and saved and saved.target == ally then die = saved.expires - 0.1 end
		return die and die - now or math.huge
	end

	local function rescue_route(me, ally, x, y, z, now, blink)
		local mx, my = H.get_xyz(me)
		if not mx or not x or H.entry_blocked(me, x, y, blink, now)
			or GridNav and GridNav.IsTraversable and not H.insec_floor(x, y, z) then return false end
		local team = Entity.GetTeamNum(me)
		local towers = Towers and Towers.GetAll and Towers.GetAll()
		for i = 1, towers and #towers or 0 do
			local tw = towers[i]
			if Entity.IsEntity(tw) and Entity.IsAlive(tw) and not Entity.IsDormant(tw) and Entity.GetTeamNum(tw) ~= team then
				local tx, ty = H.get_xyz(tw)
				if tx then
					local r = math.max(700, NPC.GetAttackRange(tw) or 0) + H.get_hull(me) + 32
					local near = blink and H.dist2d_xy(tx, ty, x, y) or H.point_to_seg_dist(tx, ty, mx, my, x, y)
					if near <= r then return false end
				end
			end
		end
		local heroes, enemies, support = H.heroes(), 0, 0
		for i = 1, #heroes do
			local h = heroes[i]
			if h ~= me and h ~= ally and h and Entity.IsEntity(h) and Entity.IsAlive(h) and not Entity.IsDormant(h) and not NPC.IsIllusion(h) then
				local hx, hy = H.get_xyz(h)
				if hx then
					local d = H.dist2d_xy(hx, hy, x, y)
					if Entity.GetTeamNum(h) == team then
						if d <= 600 and not H.is_stunned_or_hexed(h) then support = support + 1 end
					elseif H.is_valid_enemy_hero(h, team) then
						if d <= 550 then enemies = enemies + 1 end
						if not blink and not NPC.HasModifier(h, "modifier_legion_commander_duel")
							and H.point_to_seg_dist(hx, hy, mx, my, x, y) < 225 then return false end
					end
				end
			end
		end
		return enemies <= 1 + support
	end

	local function duel_budget(me, ally, now)
		local die = H.observed_end(ally, "modifier_legion_commander_duel")
		if not die or die <= now then return math.huge end
		local speed = math.max(100, NPC.GetMoveSpeed and NPC.GetMoveSpeed(me) or 300)
		return speed * (die - now - H.get_ping() - 0.06)
	end

	local function duel_step(me, ally, x, y, z, now)
		local mx, my = H.get_xyz(me)
		if not mx or H.target_in_zone(ally) or H.is_rooted(me) or H.has_state_safe(me, "MODIFIER_STATE_TETHERED") then return false end
		if H.dist2d_xy(mx, my, x, y) > duel_budget(me, ally, now) then return false end
		return rescue_route(me, ally, x, y, z, now, false)
	end

	local function enemy_kick_lane(me, ally, enemy, ox, oy, x, y, now)
		if H.entry_blocked(enemy, x, y, false, now) or H.is_debuff_immune(enemy) or H.is_petrified(enemy) then return false end
		for id in pairs(K.ALLY_PRIORITY_CC_MODS) do
			if id ~= "modifier_legion_commander_duel" and NPC.HasModifier(enemy, id) then return false end
		end
		local heroes, team = H.heroes(), Entity.GetTeamNum(me)
		for i = 1, #heroes do
			local h = heroes[i]
			if h and h ~= me and h ~= ally and Entity.IsEntity(h) and Entity.IsAlive(h)
				and Entity.GetTeamNum(h) == team and not Entity.IsDormant(h) and not NPC.IsIllusion(h) then
				local hx, hy = H.get_xyz(h)
				if hx and H.point_to_seg_dist(hx, hy, ox, oy, x, y) < 330 then return false end
			end
		end
		return true
	end

	local rescue_turns = { {0.8660254, 0.5}, {0.5, 0.8660254}, {0, 1}, {-0.5, 0.8660254} }

	local function rescue_kick(me, ally, mx, my, ax, ay, az, sx, sy, dist, spec, now, statue, opponent, alternatives, walk)
		local dx, dy = H.unit_dir(sx - ax, sy - ay)
		local ox, oy
		if opponent then ox, oy = H.get_xyz(opponent) end
		if ox then
			local ux, uy, gap = H.unit_dir(ax - ox, ay - oy)
			if gap > 1 and dx*ux + dy*uy < 0.25 then dx, dy = ux, uy end
		end
		local len = statue and spec.rock_dist or spec.unit_dist
		local function safe(x, y)
			if not rescue_position(ally, Entity.GetTeamNum(me), ax, ay, x, y, az, now, statue) then return false end
			if ox and H.dist2d_xy(ox, oy, x, y) < H.dist2d_xy(ox, oy, ax, ay) + math.min(200, len * 0.5) then return false end
			return true
		end
		local lx, ly = ax + dx*len, ay + dy*len
		local plan = H.calc_q_unit_kick(me, ally, lx, ly, now)
		local ground = plan.ok and plan.mode == "ground" and not H.has_closer_kickable_or_stone(me, ally, dist + 14, now)
		local function point(ux, uy, x, y)
			for i = 1, 2 do
				local aim = i == 1 and 900 or 1350
				local tx, ty = ax + ux*aim, ay + uy*aim
				if not H.find_stone_near(tx, ty, spec.search_aoe + 8, true, now) then
					return "ground", tx, ty, x, y
				end
			end
		end
		local primary = safe(lx, ly)
		if primary and ground then
			local mode, tx, ty = point(dx, dy, lx, ly)
			if mode then return mode, tx, ty, lx, ly end
		end
		local ux, uy = H.unit_dir(ax - mx, ay - my)
		local x, y = ax + ux*len, ay + uy*len
		local unit_range = spec.cast_range
		if ox and state.save.entered == ally then unit_range = unit_range + math.max(0, H.get_hull(ally) - 6) end
		if dist <= unit_range and dist > 1 and safe(x, y)
			and ((plan.ok and ux*dx + uy*dy >= 0.819) or ox) then
			return "unit", nil, nil, x, y
		end
		if alternatives then
			local pad = math.min(115, spec.cast_range - 8, spec.search_aoe - 12)
			if ox and walk and dist > unit_range and safe(x, y)
				and duel_step(me, ally, ax - ux*pad, ay - uy*pad, az, now) then
				return "step", ax - ux*pad, ay - uy*pad
			end
			if not primary or ground then
				for i = 1, #rescue_turns do
					local cs, sn = rescue_turns[i][1], rescue_turns[i][2]
					for sign = -1, 1, 2 do
						local vx, vy = dx*cs - dy*sn*sign, dy*cs + dx*sn*sign
						local fx, fy = ax + vx*len, ay + vy*len
						if (not ox or (ax - ox)*vx + (ay - oy)*vy >= 0) and safe(fx, fy) then
							if ground then
								local mode, tx, ty = point(vx, vy, fx, fy)
								if mode then return mode, tx, ty, fx, fy end
							elseif walk and duel_step(me, ally, ax - vx*pad, ay - vy*pad, az, now) then
								return "step", ax - vx*pad, ay - vy*pad
							end
						end
					end
				end
			end
		end
		if primary then return "step", ax - dx*100, ay - dy*100 end
	end

	local function save_sent(ally, ab, now, ax, ay, duration, duel, danger, lx, ly, opponent)
		local s = state.save
		s.effect = { target = ally, ability = ab, at = now, x = ax, y = ay, duel = duel, danger = danger,
			dx = lx - ax, dy = ly - ay, opponent = opponent,
			retry = now + 0.36 + H.get_ping(), until_at = now + math.max(0.42, duration + 0.22) + H.get_ping() }
		s.shield, s.walk_to = nil, nil
		s.next_order_at = now + 0.08
	end

	local function awaiting_save(ally, ax, ay, now, duel, danger)
		local s, rec = state.save, state.save.effect
		if not rec or rec.target ~= ally then return false end
		if now < rec.at or (duel and not rec.duel) or (danger >= 3 and rec.danger < 3) then s.effect = nil return false end
		if now >= rec.until_at and not (rec.duel and duel and (rec.moved or rec.kicked_enemy)) then
			s.effect = nil
			return false
		end
		local displacement = H.dist2d_xy(ax, ay, rec.x, rec.y)
		local progress = (ax-rec.x)*rec.dx + (ay-rec.y)*rec.dy
		local moved = displacement >= 70 and progress > 0
		local enemy = rec.opponent
		local near = false
		if enemy and Entity.IsEntity(enemy) and Entity.IsAlive(enemy) and not Entity.IsDormant(enemy) then
			local x, y = H.get_xyz(enemy)
			near = x and H.dist2d_xy(x, y, ax, ay) < (NPC.GetAttackRange(enemy) or 150) + 100
		end
		if rec.kicked_enemy and not near and now - rec.at < 7 then return true end
		if moved and not rec.moved and (not rec.actor or rec.used) then
			rec.moved = true
			H.trace("save", NPC.GetUnitName(ally), "OBS", "ally_moved", now)
		end
		if rec.moved and rec.duel and duel and not near and now - rec.at < 7 then return true end
		if now >= rec.until_at then s.effect = nil return false end
		if now < rec.retry then return true end
		if duel and not rec.moved and progress <= 0 and displacement >= 70 then
			s.effect = nil
			failed(ally, "Q", now)
			return false
		end
		if rec.moved then return true end
		local ab = rec.ability
		if ab and Entity.IsAbility(ab) and (H.is_ab_in_phase(ab) or (Ability.GetCooldown and (Ability.GetCooldown(ab) or 0) > 0)) then
			return true
		end
		s.effect = nil
		failed(ally, ab == state.ab.q and "Q" or "E", rec.at)
		H.trace("save", NPC.GetUnitName(ally), "SKIP", "displacement_unconfirmed", now)
		return false
	end

	function H.save_shield_target(me, now)
		local s, r = state.save, state.save.shield
		if not r then return end
		local ally = r.target
		if now < r.at or now > r.expires or not Entity.IsEntity(ally) or not Entity.IsAlive(ally)
			or Entity.IsDormant(ally) or Entity.GetTeamNum(ally) ~= Entity.GetTeamNum(me) then
			s.shield = nil
			return
		end
		if H.is_petrified(ally) then
			if not r.seen then H.trace("save_aghs_f", NPC.GetUnitName(ally), "OBS", "petrified", now) end
			r.seen = true
		elseif r.seen or now > r.confirm then
			if not r.seen then
				s.failed_f, s.failed_at = ally, now
				H.trace("save_aghs_f", NPC.GetUnitName(ally), "SKIP", "f_unconfirmed", now)
			end
			s.shield = nil
			return
		end
		return ally
	end

	function H.send_save_f(me, ally, f, now, cp, ping, dist, why, no_move)
		local s = state.save
		if not H.order_cast_target(me, f, ally, false) then failed(ally, "F", now) return false end
		s.shield = { target = ally, at = now, confirm = now + cp + ping + 0.45,
			expires = now + cp + ping + H.ab_val(f, "duration", 2.4) + 0.10, auto_bg = why == "control_danger" }
		if no_move then
			s.preserve = s.preserve or {}
			for target, rec in pairs(s.preserve) do
				if now < rec.at or now > rec.expires or not Entity.IsEntity(target) or not Entity.IsAlive(target) then
					s.preserve[target] = nil
				end
			end
			s.preserve[ally] = s.shield
		end
		if state.active_mode == "SAVE" and ui.save_key:IsDown() then
			s.manual_done, s.manual_at = ally, now
		end
		s.cast_lock_until, s.next_order_at, s.walk_to = now + cp, now + 0.05, nil
		H.hud_hint("F", "save_stone", ally, now)
		note(ally, "save_aghs_f", "CAST", why, now, dist, why == "duel", false)
		return true
	end

	local function preserve_statue(ally, now, statue)
		local s = state.save
		local rec = s.preserve and s.preserve[ally]
		if not rec then return false end
		if now < rec.at or now > rec.expires or not Entity.IsEntity(rec.target) or not Entity.IsAlive(rec.target) then
			s.preserve[ally] = nil
			return false
		end
		if statue then rec.seen = true return true end
		if not rec.seen and now <= rec.confirm then return true end
		s.preserve[ally] = nil
		return false
	end

	local function save_f_ready(me, ally, ab, mana, now)
		local s = state.save
		if not cfg.save_allow_aghs then return nil, nil, "save_f_off" end
		if not H.has_scepter(me) then return nil, nil, "save_no_aghs" end
		ab.f = NPC.GetAbility(me, K.AB_F)
		local f = ab.f
		if not f or not Entity.IsAbility(f) or (Ability.IsHidden and Ability.IsHidden(f)) then return nil, nil, "save_wait" end
		local cd = Ability.GetCooldown and Ability.GetCooldown(f) or 0
		if cd > 0 then return nil, nil, "cooldown", cd end
		if mana < H.ability_mana(f, 150) then return nil, nil, "mana" end
		if unavailable(ally, "F", now) or not save_ready(f, mana, 150)
			or (s.failed_f == ally and now >= s.failed_at and now - s.failed_at < 2) then return nil, nil, "save_wait" end
		return f, math.max(0.05, Ability.GetCastPoint and Ability.GetCastPoint(f, true) or 0.2)
	end

	local function save_jump(me, ally, now, dist, duel, grab, danger, ready_q, ready_f, cc)
		local s, ab, team = state.save, state.ab, Entity.GetTeamNum(me)
		if s.entered == ally or not ui.save_key:IsDown() or state.auto_target or danger < 1
			or not (ready_q or ready_f) or (not cfg.save_blink and not cfg.save_roll)
			or H.is_rooted(me) or H.has_state_safe(me, "MODIFIER_STATE_TETHERED") or H.is_rolling(me)
			or H.target_in_zone(ally) or H.is_petrified(ally) then return false end
		local mx, my = H.get_xyz(me)
		local ax, ay, az = H.get_xyz(ally)
		local qs = H.get_q_spec(me, ab.q)
		local reach = ready_q and qs.search_aoe or K.F_ALLY_STONE_RANGE + H.get_cast_bonus(me)
		local ms = math.max(100, NPC.GetMoveSpeed and NPC.GetMoveSpeed(me) or 300)
		local walk = (dist - reach + 15) / ms
		if walk <= 0.32 then return false end
		local mod = duel and "modifier_legion_commander_duel" or grab and grab.id
		local die = mod and H.observed_end(ally, mod)
		local rem = die and die - now or (cc.hard_cc_rem > 0 and not cc.hard_unknown and cc.hard_cc_rem or nil)
		local ping, mana = H.get_ping(), NPC.GetMana(me) or 0
		local post = ping + (ready_q and 0.14 or 0.32)
		if rem and rem <= ping + post + 0.10 then return false end
		if H.entry_blocked(me, ax, ay, true, now) then return false end
		local enemy = duel and duel_opponent(ally, team, ax, ay)
		local ex, ey
		if enemy then ex, ey = H.get_xyz(enemy) end
		local cost = ready_q and H.ability_mana(ab.q, 100) or H.ability_mana(ab.f, 150)
		local function remember(kind, x, y, duration)
			s.entered, s.walk_to = ally, nil
			s.entry = { kind = kind, ally = ally, x = x, y = y, at = now, until_at = now + duration, mod = mod }
			s.next_order_at = now + 0.04
			H.hud_plan("SAVE", ally, x, y, now)
			return true
		end
		if cfg.save_blink and cfg.items_enable and H.is_combo_item_enabled("item_blink") and not H.is_muted(me) then
			local blink = H.find_hero_item(me, "item_blink")
			if H.is_item_ready(me, blink, mana, false) and mana >= cost + H.ability_mana(blink, 0) then
				local range = H.get_blink_range(me, blink) - 16
				local sx, sy = H.calc_ally_safe_dest(ally, team)
				local dx, dy = H.unit_dir(sx - ax, sy - ay)
				if ex then
					local ux, uy, d = H.unit_dir(ax - ex, ay - ey)
					if d > 1 and dx*ux + dy*uy < 0.25 then dx, dy = ux, uy end
				end
				local pad = ready_q and math.min(110, qs.cast_range - 8) or reach - 55
				if not ready_q then dx, dy = H.unit_dir(ax-mx, ay-my) end
				for i = 1, 3 do
					local cs, sn = i == 1 and 1 or 0.84, i == 1 and 0 or i == 2 and 0.54 or -0.54
					local ux, uy = dx*cs - dy*sn, dy*cs + dx*sn
					local bx, by = ax - pad*ux, ay - pad*uy
					if H.dist2d_xy(mx, my, bx, by) <= range and H.insec_floor(bx, by, az)
						and rescue_route(me, ally, bx, by, az, now, true)
						and (not ex or (H.dist2d_xy(ex, ey, bx, by) > H.get_hull(me) + H.get_hull(enemy) + 4
							and (not ready_q or (ax-ex)*ux + (ay-ey)*uy >= 0)))
						and (not ready_q or not H.entry_blocked(me, ax+ux*qs.unit_dist, ay+uy*qs.unit_dist, true, now)) then
						if H.try_blink_to(me, bx, by, az, now, "save_blink", NPC.GetUnitName(ally)) then
							return remember("blink", bx, by, 0.34 + ping)
						end
						break
					end
				end
			end
		end
		if grab or not cfg.save_roll or not rem or not save_ready(ab.w, mana, 50)
			or mana < cost + H.ability_mana(ab.w, 50) then return false end
		if not enemy and not duel and cc.hard_cc_rem > 0 then
			local hs, closest = H.heroes(), 190
			for i = 1, #hs do
				local h = hs[i]
				if H.is_valid_enemy_hero(h, team) and not (NPC.IsRunning and NPC.IsRunning(h)) then
					local x,y = H.get_xyz(h)
					local d = x and H.dist2d_xy(ax, ay, x, y)
					if d and d < closest then enemy, ex, ey, closest = h, x, y, d end
				end
			end
		end
		if not ex or H.target_in_zone(enemy) or H.get_unit_cc_rem(enemy, now).is_bkb or H.avoid_return(me, enemy) then return false end
		local reserve = cfg.stone_reserve or 1
		local spec = H.get_w_spec(me, ab.w)
		local plan = H.predict_roll_aim(me, enemy, now, H.dist2d_xy(mx,my,ex,ey) > spec.dist - 15, reserve, { fixed = true })
		if not plan.ok or plan.t_end + post >= rem or (duel and plan.t_hit or plan.t_end) + 0.05 >= walk then return false end
		local x, y = ex + plan.dir_x * 80, ey + plan.dir_y * 80
		if H.dist2d_xy(ax, ay, x, y) > reach - 8 or not H.insec_floor(x, y, az)
			or not rescue_route(me, ally, x, y, az, now, false) or H.entry_blocked(me, x, y, true, now) then return false end
		if not H.order_cast_pos(me, ab.w, ex, ey, az, false) then return false end
		H.start_roll_watch(me, ex, ey, enemy, plan.use_rock and not plan.existing_rock, now, false, plan.use_rock,
			reserve, { kind = "save", ally = ally, mod = mod })
		H.trace("save_w", NPC.GetUnitName(enemy), "CAST", duel and "duel" or "close_gap", now)
		return remember("roll", x, y, plan.t_end + 0.40)
	end

	function H.try_save_ally(me, ally, danger_lvl, is_duel, is_manual, now, stationary, cause, moving)
		if not ally then return false, true end
		local mx, my = H.get_xyz(me)
		local ax, ay, az = H.get_xyz(ally)
		if not mx or not ax then return false, true end
		local s, ab, my_team = state.save, state.ab, Entity.GetTeamNum(me)
		local mana, ping = NPC.GetMana(me) or 0, H.get_ping()
		local q, e = ab.q, ab.e
		local dist = H.dist2d_xy(mx, my, ax, ay)
		local statue = H.is_petrified(ally)
		local walking = is_manual and not stationary
		local manual_mode = walking and ui.save_key:IsDown() and cfg.save_mode or 0
		if preserve_statue(ally, now, statue) then
			local rec = s.preserve and s.preserve[ally]
			if not (is_manual and manual_mode ~= 2 and rec and rec.auto_bg) then
				H.hud_hint("F", statue and "save_keep" or "save_stone", ally, now)
				return false, true
			end
		end
		if walking and (manual_mode > 0 or s.manual_done == ally) then
			local current = H.save_shield_target(me, now)
			if current == ally and not statue then return false, true end
			if s.manual_done == ally and not statue then
				if manual_mode ~= 2 and ((s.failed_f == ally and s.failed_at >= s.manual_at) or danger_lvl >= 2) then s.manual_done = nil
				else return false, true end
			end
		end
		local skip_late_f
		if manual_mode > 0 then
			if not statue then
				if manual_mode == 1 and (s.duel_target == ally and not is_duel or s.grab_target == ally and danger_lvl < 2)
					and danger_lvl < 3 then return false, true end
				if H.is_self_channelling(ally) then
					H.hud_hint("F", "save_channel", ally, now)
					return false, true
				end
				if s.effect and s.effect.target == ally and now >= s.effect.at and now < s.effect.until_at then return false, true end
				local f, cp, reason, cd = save_f_ready(me, ally, ab, mana, now)
				local reach = K.F_ALLY_STONE_RANGE + H.get_cast_bonus(me)
				local live = f and dist <= reach and not H.is_silenced(me)
					and not H.get_unit_cc_rem(ally, now).is_invuln
				if live and manual_mode == 1 then
					local die = is_duel and H.observed_end(ally, "modifier_legion_commander_duel")
					local cast = not is_duel and H.grab_info(ally, my_team, now)
					local rem = die and die - now or cast and cast.rem
					if not rem and H.get_hp_pct(ally) >= 0.35 then
						rem = H.get_unit_cc_rem(ally, now).rescue_rem
					end
					skip_late_f = rem and rem <= cp + ping + 0.05
					if skip_late_f then
						if is_duel then s.duel_target = ally elseif cast then s.grab_target = ally end
						note(ally, "save_aghs_f", "SKIP", "f_late", now, dist, is_duel, false)
					end
				end
				if live and not skip_late_f and H.send_save_f(me, ally, f, now, cp, ping, dist, "manual", manual_mode == 2) then
					return true, true
				end
				if manual_mode == 2 then
					local why = reason or (dist > reach and "save_range") or (H.is_silenced(me) and "save_silence")
						or (H.get_unit_cc_rem(ally, now).is_invuln and "save_invuln") or "save_wait"
					H.hud_hint("F", why, ally, now, cd or math.max(0, math.ceil(dist - reach)))
					note(ally, "save_aghs_f", "SKIP", why, now, dist, is_duel, false)
					return false, true
				end
			elseif manual_mode == 2 then
				H.hud_hint("F", "save_keep", ally, now)
				return false, true
			end
		end
		if is_duel and not is_manual and Modifier and Modifier.GetCaster and NPC.GetModifier and H.get_hp_pct(ally) >= 0.30 then
			local mod = NPC.GetModifier(ally, "modifier_legion_commander_duel")
			if mod and Modifier.GetCaster(mod) == ally then
				note(ally, "save", "SKIP", "own_duel", now, dist, true, statue)
				return false, true
			end
		end
		if is_manual then
			if is_duel then s.duel_target = ally
			elseif s.duel_target == ally and danger_lvl < 3 then
				H.hud_hint("Q", "duel_over", ally, now)
				note(ally, "save", "SKIP", "duel_over", now, dist, false, statue)
				return false, true
			end
		end
		local grab = not is_duel and not statue and H.grab_info(ally, my_team, now)
		local hook, pull_from
		if danger_lvl < 3 and not is_duel and not grab and not statue then hook, pull_from = H.hook_status(ally, my_team, now) end
		if hook == "hook_ignore" then return false, true end
		if pull_from and H.get_enemy_channel_info(pull_from, now, true) == "pudge_dismember" then return false, true end
		local extract = hook or ((cause == "area_escape" or cause == "taunt_escape" or (not walking and cause == "long_control")) and cause or nil)
		if is_manual and (grab or extract or cause == "long_control" or H.target_in_zone(ally)) then
			s.grab_target = ally
		elseif is_manual and s.grab_target == ally and not statue and not hook and danger_lvl < 2 then
			note(ally, "save", "SKIP", "grab_over", now, dist, false, false)
			return false, true
		end
		local shield = H.save_shield_target(me, now)
		if shield == ally and not statue then return false, true end
		local rec = state.util.check_interrupt
		if rec and now >= rec.at and now < rec.until_at and grab and grab.name == rec.name
			and (rec.target == grab.caster or (rec.hold and rec.hold.ally == ally)) then return true, true end
		if not grab and not is_duel and not statue and cfg.auto_interrupt and danger_lvl >= 3
			and (NPC.HasModifier(ally, "modifier_enigma_black_hole_pull") or NPC.HasModifier(ally, "modifier_enigma_black_hole_pull_scepter")) then
			local owner = effect_caster(ally, "modifier_enigma_black_hole_pull") or effect_caster(ally, "modifier_enigma_black_hole_pull_scepter")
			if rec and rec.name == "enigma_black_hole" and now < rec.until_at
				and (rec.target == owner or (rec.hold and rec.hold.ally == ally)) then return true, true end
			if owner and H.is_valid_enemy_hero(owner, my_team) and H.get_enemy_channel_info(owner, now, true) == "enigma_black_hole" then
				if now >= state.util.next_order_at then
					local pick = H.pick_interrupt(me, now, false, { ally = ally, caster = owner, name = "enigma_black_hole" }, true)
					if pick and H.run_interrupt(me, now, pick) then return true end
				end
			elseif s.hole_caster and owner == s.hole_caster and now >= s.hole_at and now - s.hole_at < 0.20 + ping then
				return false, true
			end
			if not NPC.HasModifier(ally, "modifier_enigma_black_hole_pull") and not H.is_stunned_or_hexed(ally) then return false, true end
		end
		if moving and not extract then return false, true end
		if grab and grab.caster and H.grab_already_handled(grab, now) then return false, true end
		if grab and cfg.auto_interrupt then
			if now < state.util.next_order_at then return false, true end
			local pick = H.pick_interrupt(me, now, false, grab)
			if pick and H.run_interrupt(me, now, pick) then return true end
		end
		if H.is_silenced(me) then return false, true end
		if awaiting_save(ally, ax, ay, now, is_duel, danger_lvl) then return false, true end
		local cc = H.get_unit_cc_rem(ally, now)
		if cc.is_invuln and not statue then
			note(ally, "save_e", "SKIP", "pull_invulnerable", now, dist, is_duel, false)
			return false, true
		end
		local qs, es = H.get_q_spec(me, q), H.get_e_spec(me, e)
		local left = statue and statue_left(ally, now) or math.huge
		if statue and (left <= ping + 0.08 or not is_duel and not rescue_position(ally, my_team, ax, ay, nil, nil, az, now, true)) then
			H.hud_hint("F", "save_keep", ally, now)
			note(ally, "save_statue", "SKIP", "save_keep", now, dist, is_duel, true)
			return false, true
		end
		local unsafe = movement_risk(ally)
		local ready_q = not unsafe and not grab and not H.has_state_safe(ally, "MODIFIER_STATE_CANNOT_BE_MOTION_CONTROLLED") and cfg.save_allow_q and not unavailable(ally, "Q", now) and save_ready(q, mana, 100)
		local pull_range = (stationary or extract) and es.ally_range or (es.ally_range + H.get_hull(ally) - 10)
		local lx_pull, ly_pull, projected, reject
		if unsafe then reject = "pull_risk"
		elseif grab or is_duel or H.ally_pull_locked(ally, cc) then reject = "pull_locked"
		elseif not e or not Entity.IsAbility(e) or Ability.GetLevel(e) <= 0 then reject = "pull_unlearned"
		elseif Ability.GetCooldown and (Ability.GetCooldown(e) or 0) > 0 then reject = "pull_cd"
		elseif mana < H.ability_mana(e, 75) then reject = "pull_mana"
		elseif not save_ready(e, mana, 75) then reject = "pull_not_ready"
		elseif dist > pull_range then reject = "pull_range"
		elseif hook == "hook_pull" then
			projected = hook_projection(ally, pull_from, now, mx, my, ax, ay, ping)
			if not projected or projected > pull_range then reject = "hook_receding" end
		end
		if not reject then
			lx_pull, ly_pull = H.pull_landing(me, ally, now, pull_from, extract ~= nil or cause == "long_control", cause)
			if not lx_pull then reject = "pull_landing" end
		end
		local can_pull = not reject
		local e_only = moving or not is_manual or hook == "hook_pull" or unsafe
		local pull_ok = can_pull and not unavailable(ally, "E", now)
		if not is_manual and extract == "long_control" and not pull_ok then
			local r = s.pressure and s.pressure[ally]
			local fallback = "control_e_only"
			if r and r.emergency_at == now and not moving and not unsafe and not statue and cfg.save_allow_aghs
				and not cc.is_bkb and not H.is_debuff_immune(ally) and not H.is_self_channelling(ally) then
				local f, cp = save_f_ready(me, ally, ab, mana, now)
				if dist > K.F_ALLY_STONE_RANGE + H.get_cast_bonus(me) then fallback = "control_f_range"
				elseif not f then fallback = "control_f_unavailable"
				elseif not cc.rescue_rem or cc.rescue_rem <= cp + ping + 0.08 then fallback = "control_f_late"
				elseif H.send_save_f(me, ally, f, now, cp, ping, dist, "control_danger", true) then return true
				else fallback = "control_f_refused" end
			end
			if r then control_log(ally, cc, r, fallback, now) end
		end
		if extract and not pull_ok then
			if cfg.debug_trace then
				local skip_key = (reject or "pull_retry") .. ":" .. tostring(extract)
				if s.skip_tgt ~= ally or s.skip_key ~= skip_key or now < (s.skip_at or 0) or now - s.skip_at >= 0.35 then
					s.skip_tgt, s.skip_key, s.skip_at = ally, skip_key, now
					H.trace("save_e", NPC.GetUnitName(ally), "SKIP", reject or "pull_retry", now,
						string.format(" reason=%s range=%.0f limit=%.0f projected=%.0f cd=%.2f", extract, dist, pull_range,
							projected or -1, e and Entity.IsAbility(e) and Ability.GetCooldown and Ability.GetCooldown(e) or -1))
				end
			end
			if e_only then return false, true end
		end
		local first_q = is_duel or statue or (not extract and s.entered == ally and ready_q and dist <= qs.search_aoe)
		local plan, x, y, lx, ly
		local function kick()
			if not ready_q or dist > qs.search_aoe then return false end
			local sx, sy = H.calc_ally_safe_dest(ally, my_team)
			local opponent = is_duel and duel_opponent(ally, my_team, ax, ay)
			local alternatives = is_duel and not statue and (skip_late_f or not save_f_ready(me, ally, ab, mana, now))
			plan, x, y, lx, ly = rescue_kick(me, ally, mx, my, ax, ay, az, sx, sy, dist, qs, now, statue, opponent, alternatives, walking)
			if plan ~= "ground" and plan ~= "unit" then return false end
			local sent
			if plan == "ground" then sent = H.order_cast_pos(me, q, x, y, az, false)
			else sent = H.order_cast_target(me, q, ally, false) end
			if not sent then failed(ally, "Q", now) return false end
			save_sent(ally, q, now, ax, ay, (statue and qs.rock_dist or qs.unit_dist) / qs.speed, is_duel, danger_lvl, lx, ly, opponent)
			H.hud_plan("SAVE", ally, lx, ly, now)
			note(ally, statue and "save_q_statue" or "save_q_" .. plan, "CAST",
				is_duel and "duel" or statue and "extract" or "kick_safe", now, dist, is_duel, statue)
			return true
		end
		if first_q and kick() then return true end
		if skip_late_f and is_duel then return false, true end
		if walking and ready_q and is_duel and not statue and not plan
			and (s.entered == ally or dist <= qs.search_aoe and not save_f_ready(me, ally, ab, mana, now)) then
			local opponent = duel_opponent(ally, my_team, ax, ay)
			if s.entered ~= ally then
				local mod = NPC.GetModifier and NPC.GetModifier(ally, "modifier_legion_commander_duel")
				local caster = mod and Modifier and Modifier.GetCaster and Modifier.GetCaster(mod)
				if caster ~= opponent then opponent = nil end
			end
			local ox, oy = H.get_xyz(opponent)
			if ox and NPC.HasModifier(opponent, "modifier_legion_commander_duel") and not H.target_in_zone(opponent) then
				local dx, dy, reach = H.unit_dir(ox - mx, oy - my)
				local ux, uy, gap = H.unit_dir(ox - ax, oy - ay)
				local enemy_cc = H.get_unit_cc_rem(opponent, now)
				if gap < (NPC.GetAttackRange(opponent) or 150) + 100 and reach > 1 and reach <= qs.cast_range
					and dx*ux + dy*uy > 0.25 and not enemy_cc.is_invuln and not enemy_cc.is_bkb
					and not H.is_linkens_protected(opponent) and not (cfg.reflect_safe and H.is_spell_reflect_active(opponent))
					and not H.has_state_safe(opponent, "MODIFIER_STATE_CANNOT_BE_MOTION_CONTROLLED")
					and enemy_kick_lane(me, ally, opponent, ox, oy, ox + dx*qs.unit_dist, oy + dy*qs.unit_dist, now)
					and H.order_cast_target(me, q, opponent, false) then
					save_sent(ally, q, now, ax, ay, qs.unit_dist / qs.speed, true, danger_lvl, ax - dx, ay - dy, opponent)
					s.effect.kicked_enemy = true
					note(opponent, "save_q_enemy", "CAST", "duel", now, reach, true, false)
					return true
				end
			end
		end
		local f_ready, f_range = false, K.F_ALLY_STONE_RANGE + H.get_cast_bonus(me)
		if not skip_late_f and (not extract or (not e_only and not pull_ok)) and not statue and cfg.save_allow_aghs and H.has_scepter(me) and not (grab and (cc.is_bkb or H.is_debuff_immune(ally))) then
			local f, cp = save_f_ready(me, ally, ab, mana, now)
			f_ready = f ~= nil
			local want = danger_lvl >= 3 or (is_manual and H.get_hp_pct(ally) < 0.30 and danger_lvl >= 1)
				or (danger_lvl == 2 and not H.is_debuff_immune(ally) and not can_pull)
			if want and f_ready and dist <= f_range and (not grab or not grab.rem or grab.rem > ping + cp + 0.05) then
				if H.send_save_f(me, ally, f, now, cp, ping, dist, is_duel and "duel" or "lethal", false) then return true end
				f_ready = false
			end
		end
		if grab then
			if walking and cfg.save_roll and cfg.auto_interrupt and grab.caster and not H.target_in_zone(ally)
				and not H.target_in_zone(grab.caster) and ui.save_key:IsDown() and s.entered ~= ally then
				grab.roll = true
				local roll = H.pick_interrupt(me, now, false, grab)
				if roll and H.run_interrupt(me, now, roll) then s.entered = ally return true end
			end
			if walking and f_ready and save_jump(me, ally, now, dist, false, grab, danger_lvl, false, true, cc) then return true end
			note(ally, "save", "SKIP", "grab_no_interrupt", now, dist, false, false)
			if walking and f_ready and dist > f_range then
				local ms = NPC.GetMoveSpeed and NPC.GetMoveSpeed(me) or 300
				if grab.rem and grab.rem > (dist - f_range + 20) / math.max(ms, 100) + ping + 0.25 then
					local dx, dy = H.unit_dir(mx - ax, my - ay)
					return H.save_approach(me, ally, ax + dx*(f_range-20), ay + dy*(f_range-20), az, now), true
				end
			end
			return false, true
		end
		if unsafe then
			note(ally, "save", "SKIP", "pull_risk", now, dist, is_duel, statue)
			return false, true
		end
		local stone_pull = statue and not is_duel and dist > qs.search_aoe and dist <= es.stone_range and save_ready(e, mana, 75)
			and left > es.cast_point + ping + 0.06 and not H.ally_pull_locked(ally, { root_rem = cc.root_rem })
		if stone_pull then
			lx_pull, ly_pull = H.pull_landing(me, ally, now)
			stone_pull = lx_pull ~= nil and rescue_position(ally, my_team, ax, ay, lx_pull, ly_pull, az, now, true)
		end
		if not unavailable(ally, "E", now) and (stone_pull or (not statue and can_pull and (extract or is_manual or H.is_es_safer_than_ally(me, ally, my_team)))) then
			if H.order_cast_target(me, e, ally, false) then
				save_sent(ally, e, now, ax, ay, es.cast_point + (dist - 100) / (statue and es.pull_speed or es.ally_speed), is_duel, danger_lvl, lx_pull, ly_pull)
				if not statue then
					local fx = s.effect
					fx.actor, fx.limit, fx.mana, fx.hooked = me, pull_range, mana, hook == "hook_pull"
					fx.serial, fx.revision = state.orders.serial, state.orders.revision or 0
					fx.check_until = now + es.cast_point + 0.18 + 2*ping
					s.watch = fx
					if extract and not is_manual and not state.active_mode then
						fx.move_until, fx.sent_at, fx.pull = now + math.min(0.30, es.cast_point + ping + 0.14), now, true
					end
				end
				s.cast_lock_until = now + es.cast_point + ping + 0.04
				H.hud_plan("SAVE", ally, lx_pull, ly_pull, now)
				if cfg.debug_trace and extract then
					local source = cause == "long_control" and cc.rescue_id or cause == "area_escape" and cc.area_id or extract
					H.trace("save_e", NPC.GetUnitName(ally), "CAST", extract, now, string.format(" range=%.0f limit=%.0f projected=%.0f source=%s", dist, pull_range, projected or -1, source))
				else
					note(ally, statue and "save_e_statue" or "save_e", "CAST", extract or (statue and "pull_statue" or "pull_ally"), now, dist, false, statue)
				end
				return true
			end
			failed(ally, "E", now)
			if e_only then return false, true end
		end
		if not first_q and kick() then return true end
		if statue then
			local ms = math.max(100, NPC.GetMoveSpeed and NPC.GetMoveSpeed(me) or 300)
			local can_step = plan == "step" or dist > qs.search_aoe
			if not ready_q or not can_step or not walking or left <= math.max(0, dist - 100)/ms + ping + 0.18 then
				H.hud_hint("F", "save_unsafe", ally, now)
				return false, true
			end
			local dest_x, dest_y = H.calc_ally_safe_dest(ally, my_team)
			local dx, dy = H.unit_dir(dest_x - ax, dest_y - ay)
			if not plan and not rescue_position(ally, my_team, ax, ay, ax + dx*qs.rock_dist, ay + dy*qs.rock_dist, az, now, true) then
				H.hud_hint("F", "save_unsafe", ally, now)
				return false, true
			end
		end
		if walking and not can_pull and save_jump(me, ally, now, dist, is_duel, nil, danger_lvl,
			ready_q, f_ready and danger_lvl >= 3, cc) then return true end
		if is_duel or statue or plan or (s.entered == ally and ready_q and not can_pull) then
			local missing = ready_q and dist - qs.search_aoe or math.huge
			if f_ready and dist > f_range then missing = math.min(missing, dist - f_range) end
			local why = plan == "step" and "align_q" or missing == math.huge and "no_save_spell" or missing > 0 and "save_range" or "kick_blocked"
			local reason = why
			if why == "no_save_spell" and is_duel then
				if not cfg.save_allow_q then reason = "q_disabled"
				elseif unsafe or H.has_state_safe(ally, "MODIFIER_STATE_CANNOT_BE_MOTION_CONTROLLED") then reason = "q_locked"
				elseif not q or not Entity.IsAbility(q) or Ability.GetLevel(q) <= 0 then reason = "q_unlearned"
				elseif Ability.GetCooldown and (Ability.GetCooldown(q) or 0) > 0 then reason = "q_cooldown"
				elseif mana < H.ability_mana(q, 100) then reason = "q_mana"
				else reason = "q_not_ready" end
			end
			if walking and plan ~= "step" and missing > 0 and missing < math.huge then
				local dx, dy = H.unit_dir(mx - ax, my - ay)
				local stop = ready_q and math.min(115, qs.search_aoe - 15) or (f_range - 35)
				if ready_q and is_duel and not statue and dist - stop > duel_budget(me, ally, now) then stop = qs.search_aoe - 15 end
				x, y = ax + dx*stop, ay + dy*stop
			end
			if walking and x and is_duel and not duel_step(me, ally, x, y, az, now) then
				H.hud_hint("Q", "save_unsafe", ally, now)
				note(ally, "save", "SKIP", "duel_route", now, dist, true, statue)
				return false, true
			end
			note(ally, "save", "SKIP", reason, now, dist, is_duel, statue)
			H.hud_hint("Q", why, ally, now, missing < math.huge and math.max(0, math.ceil(missing)) or 0)
			if walking and x and (plan == "step" or missing > 0 and missing < math.huge) then
				return H.save_approach(me, ally, x, y, az, now), true
			end
			return false, true
		end
		return false
	end

end

local function save_cursor_hero(me, u, team, allied)
	return u and u ~= me and Entity.IsEntity(u) and (Entity.GetTeamNum(u) == team) == allied
		and Entity.IsHero(u) and Entity.IsAlive(u)
		and not Entity.IsDormant(u) and not NPC.IsIllusion(u)
end

function H.auto_save_target(me, now)
	if not me or not now or not Entity.IsEntity(me) or not Entity.IsAlive(me) or not Input
		or not Input.GetWorldCursorPos or (Input.IsInputCaptured and Input.IsInputCaptured()) then return nil end
	local cp = Input.GetWorldCursorPos()
	if not cp or cp.x == nil or cp.y == nil then return nil end
	local heroes, team = H.heroes(), Entity.GetTeamNum(me)
	local best, ax, ay, best_dist
	for i = 1, #heroes do
		local u = heroes[i]
		if save_cursor_hero(me, u, team, true) then
			local x, y = H.get_xyz(u)
			local d = x and H.dist2d_xy(cp.x, cp.y, x, y)
			if d and d <= 130 and (not best_dist or d < best_dist) then
				best, ax, ay, best_dist = u, x, y, d
			end
		end
	end
	if not best then return nil end
	for i = 1, #heroes do
		local u = heroes[i]
		if save_cursor_hero(me, u, team, false) then
			local x, y = H.get_xyz(u)
			local d = x and H.dist2d_xy(cp.x, cp.y, x, y)
			if d and d <= 130 and (d <= best_dist or (H.dist2d_xy(ax, ay, x, y) <= H.get_hull(best) + H.get_hull(u)
				and not NPC.HasModifier(best, "modifier_legion_commander_duel") and not H.grab_info(best, team, now))) then
				return nil
			end
		end
	end
	return best
end

function H.tick_ally_save(me, now, requested_ally)
	if not me or not now then
		return false
	end
	H.get_es_abilities(me)
	state.active_mode = "SAVE"
	if requested_ally ~= nil then
		state.save.target = nil
		if not save_cursor_hero(me, requested_ally, Entity.GetTeamNum(me), true)
			or not H.get_xyz(requested_ally) then return false end
		state.save.target = requested_ally
	end
	local busy = H.is_stunned_or_hexed(me) or H.is_self_channelling(me) or state.roll.watching or H.is_rolling(me)
		or H.is_ab_in_phase(state.ab.w) or H.is_ab_in_phase(state.ab.q) or H.is_ab_in_phase(state.ab.e)
		or H.is_ab_in_phase(state.ab.r) or H.is_ab_in_phase(state.ab.f)
		or now < H.max_cast_lock_until() or now < state.save.next_order_at
	if requested_ally ~= nil then
		local lvl, duel, cause = H.get_ally_danger(requested_ally, Entity.GetTeamNum(me), now)
		if duel then state.save.duel_target = requested_ally end
		if lvl >= 3 and H.grab_info(requested_ally, Entity.GetTeamNum(me), now) then state.save.grab_target = requested_ally end
		if busy then return false end
		if lvl < 1 and state.save.duel_target ~= requested_ally then return false end
		return H.try_save_ally(me, requested_ally, lvl, duel, true, now, true, cause)
	end
	local mx, my = H.get_xyz(me)
	if not mx then
		return
	end
	local cx, cy = mx, my
	if Input and type(Input.GetWorldCursorPos) == "function" then
		local cp = Input.GetWorldCursorPos()
		if cp and cp.x ~= nil and cp.y ~= nil then
			cx, cy = cp.x, cp.y
		end
	end
	local my_team = Entity.GetTeamNum(me)
	local rad = cfg.cursor_radius or 700
	local e_spec = H.get_e_spec(me, state.ab.e)
	local pet_r = math.max(1150, e_spec.stone_range)
	local heroes = H.heroes()
	local crit, best, fall
	local near_count = 0
	local crit_d, crit_lvl, best_d, fall_d = pet_r + 0.001, 1, rad + 0.001, 1200.001
	for i = 1, #heroes do
		local a = heroes[i]
		if a ~= me and a and Entity.IsEntity(a) and Entity.IsHero(a) and Entity.IsAlive(a) and (not Entity.IsDormant(a)) and Entity.GetTeamNum(a) == my_team and (not NPC.IsIllusion(a)) then
			local ax, ay = H.get_xyz(a)
			if ax then
				local lvl, is_duel = H.get_ally_danger(a, my_team, now)
				local dc = H.dist2d_xy(cx, cy, ax, ay)
				if dc <= 200 then near_count = near_count + 1 end
				local pick = { ally = a, lvl = lvl, duel = is_duel }
				if dc < best_d then
					best, best_d = pick, dc
				end
				local dm = H.dist2d_xy(mx, my, ax, ay)
				local is_pet = NPC and type(NPC.HasModifier) == "function" and H.is_petrified(a) == true
				local crit_max = is_pet and pet_r or 1150
				if lvl >= 2 and (lvl > crit_lvl or (lvl == crit_lvl and dm < crit_d)) and dm <= crit_max then
					crit, crit_d, crit_lvl = pick, dm, lvl
				end
				if lvl >= 1 and dm < fall_d then
					fall, fall_d = pick, dm
				end
			end
		end
	end
	local pick = (best and best.lvl >= 1 and best) or crit or best or fall
	local manual_choice = (cfg.save_mode or 0) > 0 and ui.save_key:IsDown()
	if manual_choice then
		local selected = state.save.manual_pick
		local margin = not selected and best and best.duel and cfg.save_mode == 1 and near_count == 1
			and best_d > 130 and best_d <= 200 and cfg.save_allow_q and not H.has_scepter(me)
		if margin then
			for i = 1, #heroes do
				local enemy = heroes[i]
				if save_cursor_hero(me, enemy, my_team, false) then
					local ex, ey = H.get_xyz(enemy)
					if ex and H.dist2d_xy(cx, cy, ex, ey) <= 130 then margin = false break end
				end
			end
		end
		if not selected and best and (best_d <= 130 or margin) then
			selected = best.ally
			state.save.manual_pick = selected
		end
		if not selected or not save_cursor_hero(me, selected, my_team, true) or not H.get_xyz(selected) then
			state.save.target = nil
			H.hud_hint("F", "target_lost", nil, now)
			H.trace("save_select", "cursor", "SKIP", selected and "target_lost" or "aim_ally", now)
			return false
		end
		local lvl, duel = H.get_ally_danger(selected, my_team, now)
		pick = { ally = selected, lvl = lvl, duel = duel }
	end
	local entry = state.save.entry
	if entry and manual_choice and entry.ally ~= pick.ally then state.save.entry, entry = nil, nil end
	if entry then
		local a = entry.ally
		local alive = save_cursor_hero(me, a, my_team, true)
		local arrived = H.dist2d_xy(mx, my, entry.x, entry.y) <= 120
		if not alive or now < entry.at or (entry.mod and not NPC.HasModifier(a, entry.mod)) then
			state.save.entry = nil
			return false
		end
		local ended = entry.kind == "roll" and state.roll.start_at == entry.at and state.roll.result == "ended"
		if not arrived and not ended and now < entry.until_at then return false end
		local lvl, duel = H.get_ally_danger(a, my_team, now)
		if not entry.mod and lvl == 0 then state.save.entry = nil return false end
		pick = { ally = a, lvl = lvl, duel = duel }
		if not busy then
			state.save.entry = nil
			H.trace("save_entry", NPC.GetUnitName(a), "OBS", arrived and "arrived" or "unconfirmed", now)
		end
	end
	local shield = H.save_shield_target(me, now)
	if shield and (not manual_choice or shield == pick.ally) then
		local lvl, duel = H.get_ally_danger(shield, my_team, now)
		pick = { ally = shield, lvl = lvl, duel = duel }
	end
	state.save.target = pick and pick.ally or nil
	if not pick then
		H.trace("save", "none", "SKIP", "no_ally", now)
		return
	end
	local ally = pick.ally
	if state.save.entered and not shield and pick.lvl == 0 then return false end
	if pick.duel then state.save.duel_target = ally end
	if pick.lvl >= 3 and H.grab_info(ally, my_team, now) then
		state.save.grab_target, state.save.grab_x, state.save.grab_y = ally, cx, cy
	elseif state.save.grab_target and not shield and pick.lvl == 0
		and (not state.save.grab_x or H.dist2d_xy(cx, cy, state.save.grab_x, state.save.grab_y) < 130) then
		return false
	end
	if busy then return false end
	local cause
	if pick.lvl == 2 then cause = select(3, H.get_ally_danger(ally, my_team, now)) end
	local acted, hold = H.try_save_ally(me, ally, pick.lvl, pick.duel, true, now, false, cause)
	if acted or hold then return acted end
	local ax, ay, az = H.get_xyz(ally)
	local missing = ax and H.dist2d_xy(mx, my, ax, ay) - (e_spec.ally_range + H.get_hull(ally) - 10)
	if pick.duel or (not H.is_petrified(ally) and H.ally_pull_locked(ally, H.get_unit_cc_rem(ally, now))) then
		H.hud_hint("E", "locked", ally, now)
	elseif missing and missing > 0 and not H.is_petrified(ally) and H.is_ability_ready(state.ab.e, NPC.GetMana(me)) then
		H.hud_plan("SAVE", ally, mx, my, now, nil, math.ceil(missing))
	end
	if ax and H.dist2d_xy(mx, my, ax, ay) > 160 then
		local mana = NPC.GetMana(me) or 0
		if H.is_ability_ready(state.ab.e, mana) and not H.ally_pull_locked(ally, H.get_unit_cc_rem(ally, now))
			or cfg.save_allow_q and H.is_ability_ready(state.ab.q, mana) then
			return H.save_approach(me, ally, ax, ay, az, now)
		end
	end
end

function H.tick_auto_save(me, now, moving)
	if not cfg.save_auto or not me or not now then
		return false
	end
	H.ensure_es_abilities(me)
	if H.is_stunned_or_hexed(me) or H.is_self_channelling(me) or H.is_silenced(me) then
		return false
	end
	if state.roll.watching or H.is_ab_in_phase(state.ab.w) or H.is_ab_in_phase(state.ab.q) or H.is_ab_in_phase(state.ab.e) or H.is_ab_in_phase(state.ab.r) or H.is_ab_in_phase(state.ab.f) then
		return false
	end
	if now < H.max_cast_lock_until() or now < state.save.next_order_at then
		return false
	end
	local mx, my = H.get_xyz(me)
	if not mx then
		return false
	end
	local my_team = Entity.GetTeamNum(me)
	local e_spec = H.get_e_spec(me, state.ab.e)
	local ally_scan = math.max(1150, e_spec.ally_range)
	local scan_r = math.max(ally_scan, e_spec.stone_range)
	local heroes = H.heroes()
	local shield = H.save_shield_target(me, now)
	if shield and not moving then
		local lvl, duel = H.get_ally_danger(shield, my_team, now)
		if lvl > 0 and H.try_save_ally(me, shield, lvl, duel, false, now, true) then return true end
	end
	local picks, count = state.save.candidates or {}, 0
	state.save.candidates = picks
	for i = 1, #heroes do
		local a = heroes[i]
		if a ~= me and a and Entity.IsEntity(a) and Entity.IsHero(a) and Entity.IsAlive(a) and (not Entity.IsDormant(a)) and Entity.GetTeamNum(a) == my_team and (not NPC.IsIllusion(a)) then
			local ax, ay = H.get_xyz(a)
			local is_pet = NPC and type(NPC.HasModifier) == "function" and H.is_petrified(a) == true
			local max_d = is_pet and scan_r or ally_scan
			if ax and (H.dist2d_xy(mx, my, ax, ay) <= max_d or (H.dist2d_xy(mx, my, ax, ay) <= ally_scan + 400 and NPC.HasModifier(a, "modifier_pudge_meat_hook"))) then
				local lvl, is_duel, cause = H.get_ally_danger(a, my_team, now)
				if moving and is_duel then H.trace("save", NPC.GetUnitName(a), "SKIP", "manual_move", now) end
				if lvl >= 2 and (not moving or cause == "hook_pull" or cause == "hook_landed" or cause == "long_control"
					or cause == "taunt_escape" or cause == "area_escape"
					or cause == "modifier_enigma_black_hole_pull" or cause == "modifier_enigma_black_hole_pull_scepter") then
					local pct = H.get_hp_pct(a)
					count = count + 1
					local pick = picks[count] or {}
					pick.ally, pick.lvl, pick.pct, pick.duel, pick.cause = a, lvl, pct, is_duel, cause
					local j = count
					while j > 1 and (picks[j-1].lvl < lvl or (picks[j-1].lvl == lvl and picks[j-1].pct > pct)) do
						picks[j] = picks[j-1]
						j = j - 1
					end
					picks[j] = pick
				end
			end
		end
	end
	local issued = false
	for i = 1, count do
		local p = picks[i]
		if not issued and p.ally ~= shield then issued = H.try_save_ally(me, p.ally, p.lvl, p.duel, false, now, true, p.cause, moving) end
		p.ally = nil
	end
	return issued
end

function H.escape_threat(me, mx, my, range)
	local team, hs = Entity.GetTeamNum(me), H.heroes()
	local enemy, dist = nil, range
	for i = 1, #hs do
		local h = hs[i]
		if H.is_valid_enemy_hero(h, team) then
			local x, y = H.get_xyz(h)
			if x then
				local d = H.dist2d_xy(mx, my, x, y)
				if d < dist then enemy, dist = h, d end
			end
		end
	end
	return enemy, dist
end

do
local function escape_direction(me, mx, my)
	local team = Entity.GetTeamNum(me)
	if cfg.escape_dir ~= 1 and Input and Input.GetWorldCursorPos then
		local cp = Input.GetWorldCursorPos()
		if cp and cp.x and cp.y then
			local dx, dy, len = H.unit_dir(cp.x - mx, cp.y - my)
			if len > 0 then return dx, dy end
		end
	end
	local x, y = H.get_fountain_pos(team)
	if x and y then return H.unit_dir(x - mx, y - my) end
	return 0, 0
end

local function escape_ready(me, id, mana)
	if not H.ms_enabled("escape", id) then return end
	local it = H.find_hero_item(me, id)
	if it and H.is_item_ready(me, it, mana, false) and H.ability_mana(it, 0) <= mana then return it end
end

function H.track_escape_hp(me, now)
	local s = state.escape
	local health, max_hp = Entity.GetHealth(me), Entity.GetMaxHealth(me)
	if health and s.hp and max_hp and max_hp == s.max_hp and s.hp_at and now >= s.hp_at and now - s.hp_at <= 0.50
		and s.hp - health >= math.max(12, max_hp * 0.012) then
		if not s.creep_until or now > s.creep_until or s.hp - health > math.max(50, max_hp * 0.06) then s.hit = now end
		s.creep_until = nil
	end
	s.hp, s.max_hp, s.hp_at = health, max_hp, now
end

function H.escape_shot(src, dst, data, now)
	local me = Heroes.GetLocal()
	if not me or not Entity.IsEntity(me) or not Entity.IsAlive(me) or Entity.GetTeamNum(me) == Entity.GetTeamNum(src) then return end
	local s = state.escape
	local hero = Entity.IsHero(src)
	if hero then
		if NPC.IsIllusion(src) then return end
		s.other_shots = s.other_shots or {}
		s.other_shots[src] = dst ~= me and now or nil
	end
	if dst ~= me then return end
	local speed = tonumber(data.moveSpeed or data.speed)
	local x, y = H.get_xyz(src)
	local mx, my = H.get_xyz(me)
	local travel = x and mx and speed and speed > 0 and H.dist2d_xy(mx, my, x, y) / speed or 0.50
	if not hero and not (NPC.IsTower and NPC.IsTower(src)) then
		if NPC.IsCreep and NPC.IsCreep(src) then s.creep_until = now + H.clamp(travel + 0.10, 0.12, 1.50) end
		return
	end
	s.incoming_until = math.max(s.incoming_until or now, now + H.clamp(travel + 0.05, 0.10, 1.50))
end

local function escape_aim(me, enemy, now, mx, my, x, y, dist)
	local s = state.escape
	local other = s.other_shots and s.other_shots[enemy]
	if other and now >= other and now - other <= 1.25
		and (dist > 260 or (NPC.IsRanged and NPC.IsRanged(enemy))) then return false end
	if not NPC.IsAttacking or not NPC.IsAttacking(enemy) or H.is_disarmed(enemy) then return nil end
	local reach = (NPC.GetAttackRange(enemy) or 150) + (NPC.GetAttackRangeBonus and NPC.GetAttackRangeBonus(enemy) or 0)
	if dist > reach + H.get_hull(enemy) + H.get_hull(me) + 35 then return nil end
	local p = Entity.GetForwardPosition and Entity.GetForwardPosition(enemy, 100)
	if not p or not p.x or not p.y or dist < 1 then return nil end
	return (p.x-x)*(mx-x) + (p.y-y)*(my-y) >= 92*dist
end

local function escape_pressure(me, mx, my, now, rooted, hurt)
	if hurt or (state.escape.incoming_until and now < state.escape.incoming_until) then return true, true end
	local team, hs = Entity.GetTeamNum(me), H.heroes()
	local chased, emergency = false, false
	for i = 1, #hs do
		local h = hs[i]
		if H.is_valid_enemy_hero(h, team) then
			local x, y = H.get_xyz(h)
			local dist = x and H.dist2d_xy(mx, my, x, y)
			if dist and dist <= 1050 then
				local cc = H.get_unit_cc_rem(h, now)
				if not cc.is_invuln and cc.hard_cc_rem < 0.45 and not cc.hard_unknown then
					local attacking = escape_aim(me, h, now, mx, my, x, y, dist)
					local px, py = H.predict_pos(h, 0.35, now)
					local closing = px and H.dist2d_xy(mx, my, px, py) < dist - 35
					if attacking or (rooted and dist <= 650 and attacking ~= false) then emergency = true end
					if emergency or (attacking ~= false and dist <= 400) or (closing and dist <= 850) then chased = true end
					if emergency then break end
				end
			end
		end
	end
	if not emergency and Towers and Towers.GetAll and Tower and Tower.GetAttackTarget then
		local towers = Towers.GetAll() or {}
		for i = 1, #towers do
			local t = towers[i]
			if Entity.IsEntity(t) and Entity.IsAlive(t) and not Entity.IsDormant(t) and Entity.GetTeamNum(t) ~= team
				and Tower.GetAttackTarget(t) == me then return true, true end
		end
	end
	return chased, emergency
end

local function retreat_clear(me, mx, my, x, y, z, now, blink, gap, towers, roll)
	if not H.insec_floor(x, y, z) or (state.util.zones and H.entry_blocked(me, x, y, blink and not roll, now)) then return false end
	local team = Entity.GetTeamNum(me)
	if towers then
		for i = 1, #towers do
			local t = towers[i]
			if Entity.IsEntity(t) and Entity.IsAlive(t) and not Entity.IsDormant(t) and Entity.GetTeamNum(t) ~= team then
				local tx, ty = H.get_xyz(t)
				if tx then
					local r = math.max(700, NPC.GetAttackRange(t) or 0) + 50
					local d = H.dist2d_xy(tx, ty, x, y)
					local start = H.dist2d_xy(tx, ty, mx, my)
					if d < r and d <= start + 20 then return false end
					if roll and H.point_to_seg_dist(tx, ty, mx, my, x, y) < math.min(r, start - 20) then return false end
				end
			end
		end
	end
	local hs = H.heroes()
	for i = 1, #hs do
		local h = hs[i]
		if H.is_valid_enemy_hero(h, team) then
			local ex, ey = H.get_xyz(h)
			if ex then
				local start = H.dist2d_xy(ex, ey, mx, my)
				local d = H.dist2d_xy(ex, ey, x, y)
				if d < gap and (blink or d < start + 40) then return false end
				if not blink then
					if start <= 140 and (ex-mx)*(x-mx) + (ey-my)*(y-my) > 0 then return false end
					if start > 140 and H.point_to_seg_dist(ex, ey, mx, my, x, y) < 120 then return false end
				end
			end
		end
	end
	return true
end

local function retreat_towers()
	if Towers and Towers.GetAll then return Towers.GetAll() end
end

function H.escape_lane(me, mx, my, dx, dy, spec, now, wide)
	local team, towers = Entity.GetTeamNum(me), retreat_towers()
	local _, _, mz = H.get_xyz(me)
	local best, x, y, front, front_d = -1, dx, dy, nil, nil
	local can_drop = H.get_stone_charges(me) > 0 and H.is_ability_ready(state.ab.d, 0)
	local width = math.max(80, spec.radius - 20)
	for side = wide and 1 or 0, 2 do
		local fx, fy = dx, dy
		if side > 0 then
			local a, b = wide and 0.28 or 0.8, wide and 0.96 or 0.6
			if side == 2 then b = -b end
			fx, fy = a * dx - b * dy, a * dy + b * dx
		end
		local rock = can_drop or H.find_stone_on_segment(mx, my, mx + fx * 420, my + fy * 420, width, true, now)
		local len = rock and spec.rock_dist or spec.dist
		local reach = len + spec.radius + 32
		local blocker, bd = H.find_roll_bodyblocker(me, mx, my, mx + fx * reach, my + fy * reach, nil, spec.radius, team, now, spec, rock and spec.rock_speed or spec.speed)
		local tx, ty = mx + fx * len, my + fy * len
		local hazard = not blocker and not retreat_clear(me, mx, my, tx, ty, mz, now, true, 350, towers, true)
		if side == 0 then
			if not blocker and not hazard then return dx, dy, nil, nil end
			front, front_d = blocker, bd
		elseif not blocker and not hazard then
			local _, gap = H.escape_threat(me, mx + fx * len, my + fy * len, 900)
			if gap > 420 and gap > best then best, x, y = gap, fx, fy end
		end
	end
	if best >= 0 then return x, y, nil, nil end
	return dx, dy, front, front_d, true
end

local function retreat_vector(me, mx, my, mz, dx, dy, length, now, gap, towers, limit)
	for i = 0, limit do
		local ux, uy = dx, dy
		if i > 0 then
			local a, b = i < 3 and 0.8 or 0, i < 3 and 0.6 or 1
			if i % 2 == 0 then b = -b end
			ux, uy = dx*a - dy*b, dy*a + dx*b
		end
		local x, y = mx + ux*length, my + uy*length
		if retreat_clear(me, mx, my, x, y, mz, now, false, gap, towers) then return x, y end
	end
end

local function blink_exit(me, it, mx, my, mz, dx, dy, now)
	local range, towers = H.get_blink_range(me, it) - 15, retreat_towers()
	for step = 0, 3 do
		local d = range - 120 * step
		if d < 200 then break end
		local x, y = mx + dx*d, my + dy*d
		if retreat_clear(me, mx, my, x, y, mz, now, true, 350, towers) then return x, y end
	end
end

local function escape_blink(me, mx, my, mz, dx, dy, now, mana)
	local it, name = H.find_hero_item(me, "item_blink")
	if H.is_item_ready(me, it, mana, false) then
		local x, y = blink_exit(me, it, mx, my, mz, dx, dy, now)
		if x and H.order_cast_pos(me, it, x, y, mz, false) then
			state.escape.next_order_at = now + 0.10 + H.get_ping()
			state.escape.after = nil
			H.trace(name, "escape", "CAST", "blink_out", now)
			return true
		end
	end
end

local function escape_push(me, mx, my, mz, dx, dy, now, mana, urgent)
	local s = state.escape
	if (s.force_until and now < s.force_until) or not Entity.GetForwardPosition
		or H.has_state_safe(me, "MODIFIER_STATE_TETHERED") then return false end
	local it = escape_ready(me, "item_hurricane_pike", mana) or escape_ready(me, "item_force_staff", mana)
	if not it then return false end
	local len = H.ab_val(it, "push_length", 600)
	local p = Entity.GetForwardPosition(me, len)
	if not p or not p.x or not p.y or (p.x == 0 and p.y == 0 and (p.z or 0) == 0) then return false end
	local ax, ay, dist = H.unit_dir(p.x - mx, p.y - my)
	if math.abs(dist - len) > 24 then return false end
	local towers = retreat_towers()
	if ax*dx + ay*dy >= 0.94 and retreat_clear(me, mx, my, p.x, p.y, mz, now, false, 350, towers) then
		if H.order_cast_target(me, it, me, false) then
			s.turn = nil
			s.force_until = now + H.ab_val(it, "push_time", 0.5) + H.get_ping()
			s.next_order_at = s.force_until
			H.trace(Ability.GetName(it), "self", "CAST", "escape_push", now)
			return true
		end
	elseif not urgent and not H.is_rooted(me) and (not s.turn or now < s.turn) then
		if retreat_clear(me, mx, my, mx + dx*len, my + dy*len, mz, now, false, 350, towers)
			and H.order_move_pos(me, mx + dx*180, my + dy*180, mz) then
			s.turn = s.turn or (now + 0.22 + H.get_ping())
			s.next_order_at = now + 0.06
			return true
		end
	end
	return false
end

local function escape_lift(me, it, now, wind, why)
	local s = state.escape
	if not it or (s.cyclone_until and now < s.cyclone_until) then return false end
	if not H.order_cast_target(me, it, me, false) then return false end
	local ping = H.get_ping()
	local duration = H.ab_val(it, "cyclone_duration", 2.5)
	s.lift = { at = now, actor = me, it = it, wind = wind, wait = now + 0.20 + 2*ping,
		expires = now + duration + 2*ping + 0.3, speed = wind and H.ab_val(it, "tornado_speed", 300) or 0 }
	s.wind_source = wind and s.lift or nil
	s.cyclone_until = now + duration + ping
	s.turn = nil
	H.trace(Ability.GetName(it), "self", "CAST", why, now)
	return true
end

local function escape_air(me, now)
	local s = state.escape
	local lift = s.lift or s.wind_source
	if not lift then return false end
	if lift.actor ~= me or now < lift.at or now >= lift.expires then
		s.lift, s.wind_source = nil, nil
		return false
	end
	local mod = lift.wind and NPC.GetModifier(me, "modifier_wind_waker") or nil
	if not mod then mod = NPC.GetModifier(me, "modifier_eul_cyclone") end
	if not mod and Modifier.GetAbility and NPC.GetModifiers and H.has_state_safe(me, "MODIFIER_STATE_INVULNERABLE") then
		local mods = NPC.GetModifiers(me) or {}
		for i = 1, #mods do
			local v = mods[i]
			local die = Modifier.GetDieTime(v)
			if die and die > now and die <= lift.expires and Modifier.GetAbility(v) == lift.it then mod = v break end
		end
	end
	if mod then
		local origin = Modifier.GetAbility and Modifier.GetAbility(mod)
		local caster = Modifier.GetCaster and Modifier.GetCaster(mod)
		local die = Modifier.GetDieTime(mod)
		local created = Modifier.GetCreationTime and Modifier.GetCreationTime(mod)
		if (created and created > 0 and created + 0.10 < lift.at) or (origin and origin ~= lift.it) or (caster and caster ~= me) or (die and die > 0 and die <= now) then
			s.lift, s.wind_source = nil, nil
			return true
		end
		local known = origin == lift.it or caster == me
		if not known and (not s.lift or Modifier.GetName(mod) ~= "modifier_wind_waker") then return true end
		s.lift = lift
		if not lift.seen then H.trace("escape", "self", "OBS", lift.wind and "wind_confirmed" or "eul_confirmed", now) end
		lift.seen = true
		if not lift.wind or not cfg.items_enable or not H.ms_enabled("escape", "item_wind_waker")
			or now < s.next_order_at or H.is_self_channelling(me) then return true end
		local mx, my, mz = H.get_xyz(me)
		if not mx then return true end
		local dx, dy = escape_direction(me, mx, my)
		local left = die and die > 0 and die - now or lift.expires - now
		local dist = math.min(700, left*lift.speed)
		if dist >= 25 and (dx ~= 0 or dy ~= 0) then
			local x, y = retreat_vector(me, mx, my, mz, dx, dy, dist, now, 300, retreat_towers(), 4)
			if x then H.order_move_pos(me, x, y, mz) end
			s.next_order_at = now + 0.10
		end
		return true
	end
	if not lift.seen and now < lift.wait then return true end
	if lift.seen then
		s.wind_source = nil
		s.after, s.next_order_at = now + 0.35, 0
		H.trace("escape", "self", "OBS", "landed", now)
	elseif s.lift then
		H.trace("escape", "self", "SKIP", "lift_unconfirmed", now)
	end
	s.lift = nil
	return false
end
local function escape_hide(me, s, now, mana)
	if NPC.HasModifier(me, "modifier_item_dustofappearance") or NPC.HasModifier(me, "modifier_bounty_hunter_track")
		or NPC.HasModifier(me, "modifier_slardar_amplify_damage") then return false end
	local blade = escape_ready(me,"item_invis_sword",mana) or escape_ready(me,"item_silver_edge",mana)
	if not blade or not H.order_cast_no_target(me,blade,now,false) then return false end
	s.cloak = now + H.ab_val(blade,"windwalk_fade_time",0.30) + H.get_ping()
	s.next_order_at, s.turn = now+0.06, nil
	H.trace(Ability.GetName(blade), "self", "CAST", "escape_hide", now)
	return true
end
local function escape_saves(me, mx, my, mz, dx, dy, now, mana, hp, rooted, can_blink)
	local s = state.escape
	local hurt = s.hit and s.hit <= now and now - s.hit < 0.48
	local chased, emergency = escape_pressure(me, mx, my, now, rooted, hurt)
	if not chased then s.turn = nil return false end
	if not rooted and not hurt and ((s.ghost_until and now < s.ghost_until) or NPC.HasModifier(me,"modifier_ghost_state")) then return false end
	local hidden = NPC.HasModifier(me, "modifier_item_glimmer_cape_fade") or H.has_state_safe(me, "MODIFIER_STATE_INVISIBLE")
	if (hidden or (s.cloak and now < s.cloak)) and not hurt and not rooted then return false end
	local critical = hp <= cfg.escape_eul_hp
	local urgent = emergency and hp <= math.max(0.30, cfg.escape_eul_hp)
	if escape_push(me, mx, my, mz, dx, dy, now, mana, urgent) then return true end
	local wind = escape_ready(me, "item_wind_waker", mana)
	if wind and (urgent or rooted) and escape_lift(me, wind, now, true, rooted and "escape_root" or "escape_danger") then return true end
	if not hidden and not H.is_debuff_immune(me) and hp <= 0.35 and (s.incoming_until or 0) > now
		and not H.has_state_safe(me,"MODIFIER_STATE_ATTACK_IMMUNE") and not NPC.HasModifier(me,"modifier_ghost_state") then
		local ghost = escape_ready(me,"item_ghost",mana)
		if ghost and H.order_cast_no_target(me,ghost,now,false) then
			s.next_order_at, s.turn = now+0.06, nil
			s.ghost_until = now+0.18+H.get_ping()
			H.trace("item_ghost", "self", "CAST", "incoming_attack", now)
			return true
		end
	end
	if not hidden and not H.is_debuff_immune(me) and not (s.cloak and now < s.cloak) then
		local cloak = escape_ready(me, "item_glimmer_cape", mana)
		if cloak and H.order_cast_target(me, cloak, me, false) then
			s.cloak = now + H.ab_val(cloak, "initial_fade_delay", 0.5) + H.get_ping()
			s.next_order_at = now + 0.06
			s.turn = nil
			H.trace("item_glimmer_cape", "self", "CAST", "escape_chased", now)
			return true
		end
	end
	if s.cloak and now < s.cloak then return false end
	if not hidden and not rooted and escape_hide(me, s, now, mana) then return true end
	if not hidden and not rooted and not urgent and not critical and not NPC.HasModifier(me,"modifier_item_phase_boots_active") then
		local boots = escape_ready(me,"item_phase_boots",mana)
		if boots and H.order_cast_no_target(me,boots,now,false) then
			s.next_order_at, s.turn = now+0.04, nil
			H.trace("item_phase_boots", "self", "CAST", "escape_run", now)
			return true
		end
	end
	if wind and (hp < 0.65 or (emergency and (hurt or not (s.incoming_until and now < s.incoming_until)))) and escape_lift(me, wind, now, true, "escape_chased") then return true end
	if critical and not H.is_debuff_immune(me) then
		local eul = escape_ready(me, "item_cyclone", mana)
		if eul then
			local bridge = false
			if can_blink and Ability.GetCooldown then
				local blink = H.find_hero_item(me, "item_blink")
				if blink and Entity.IsAbility(blink) and (not Item or not Item.IsItemEnabled or Item.IsItemEnabled(blink)) then
					local cd = Ability.GetCooldown(blink)
					local window = H.ab_val(eul, "cyclone_duration", 2.5) - H.get_ping() - 0.10
					if cd and cd > 0 and cd <= window and mana >= H.ability_mana(eul, 175) + H.ability_mana(blink, 0) then
						bridge = blink_exit(me, blink, mx, my, mz, dx, dy, now) ~= nil
					end
				end
			end
			if emergency or bridge then
				return escape_lift(me, eul, now, false, bridge and "escape_wait_blink" or "escape_last_resort")
			end
		end
	end
	if not hidden and not rooted and not NPC.HasModifier(me, "modifier_item_phase_boots_active") then
		local boots = escape_ready(me, "item_phase_boots", mana)
		if boots and H.order_cast_no_target(me, boots, now, false) then
			s.next_order_at, s.turn = now + 0.04, nil
			H.trace("item_phase_boots", "self", "CAST", "escape_run", now)
			return true
		end
	end
	return false
end

local function escape_spell(ab, mana, cost)
	return mana >= cost and H.is_ability_ready(ab, mana)
		and (not Ability.GetCooldown or (Ability.GetCooldown(ab) or 0) <= 0)
end

local function kick_skip(s, blocker, why, now)
	if cfg.debug_trace and (s.kick_why ~= why or now >= (s.kick_log_at or 0)) then
		s.kick_why, s.kick_log_at = why, now + 0.60
		H.trace("escape_q", NPC.GetUnitName(blocker), "SKIP", why, now)
	end
	return false
end

local function escape_kick(me, blocker, mx, my, dx, dy, now, mana, reserve, radius, side)
	local s, q = state.escape, state.ab.q
	if not cfg.escape_kick_blocker or not H.is_valid_enemy_hero(blocker, Entity.GetTeamNum(me)) then return false end
	if s.kick_until and now < s.kick_until then return kick_skip(s, blocker, "pending", now) end
	local cost = H.ability_mana(q, 100) + reserve
	if mana < cost then return kick_skip(s, blocker, "mana", now) end
	if H.is_silenced(me) or not escape_spell(q, mana, cost) or (s.cloak and now < s.cloak)
		or H.has_state_safe(me, "MODIFIER_STATE_INVISIBLE") or NPC.HasModifier(me, "modifier_item_glimmer_cape_fade") then
		return kick_skip(s, blocker, "not_ready", now)
	end
	local bx, by, bz = H.get_xyz(blocker)
	if not bx then return false end
	local ux, uy, d = H.unit_dir(bx-mx, by-my)
	local spec, dot = H.get_q_spec(me, q), ux*dx + uy*dy
	if d < 1 or d > spec.search_aoe then return kick_skip(s, blocker, "range", now) end
	if side then
		if dot > 0 or d > spec.cast_range + H.get_hull(blocker) or H.dist2d_xy(mx, my, side.x, side.y) < 20
			or side.dx*dx + side.dy*dy < 0.90 then return kick_skip(s, blocker, "unsafe_angle", now) end
	elseif dot <= 0 or math.abs((bx-mx)*dy - (by-my)*dx) > radius + H.get_hull(blocker) - 10 then
		return kick_skip(s, blocker, "outside_path", now)
	end
	if H.is_debuff_immune(blocker) or H.is_petrified(blocker) or H.is_target_in_ally_cc(blocker)
		or H.is_spell_reflect_active(blocker) or H.is_linkens_protected(blocker) or H.avoid_return(me, blocker)
		or H.has_state_safe(blocker, "MODIFIER_STATE_CANNOT_BE_MOTION_CONTROLLED") then
		return kick_skip(s, blocker, "protected", now)
	end
	local cc = H.get_unit_cc_rem(blocker, now)
	if cc.is_invuln or cc.is_bkb or cc.hard_unknown or cc.hard_cc_rem > 0.30 then return kick_skip(s, blocker, "control", now) end
	local plan, lx, ly
	if side then
		lx, ly = bx + ux*spec.unit_dist, by + uy*spec.unit_dist
	else
		plan = H.calc_q_unit_kick(me, blocker, bx - dx*400, by - dy*400, now)
		if not plan.ok or plan.mode ~= "ground" or (plan.cast_x-mx)*dx + (plan.cast_y-my)*dy >= 0 then
			if not s.peel or s.peel.enemy ~= blocker or s.peel.expires < now then
				s.peel = {enemy = blocker, x = mx, y = my, dx = dx, dy = dy, expires = now + 0.58}
			end
			return kick_skip(s, blocker, "blocked_by_unit_or_stone", now)
		end
		lx, ly = plan.land_x, plan.land_y
	end
	local hs, team = H.heroes(), Entity.GetTeamNum(me)
	for i = 1, #hs do
		local h = hs[i]
		if h ~= me and h ~= blocker and Entity.IsEntity(h) and Entity.IsAlive(h) and not Entity.IsDormant(h) then
			local x, y = H.get_xyz(h)
			if x then
				if not side and H.dist2d_xy(mx, my, x, y) <= d + 12 then return kick_skip(s, blocker, "nearer_unit", now) end
				if Entity.GetTeamNum(h) == team and H.dist2d_xy(lx, ly, x, y) < 375
					and (H.get_hp_pct(h) < 0.45 or (NPC.IsRanged and NPC.IsRanged(h))) then return kick_skip(s, blocker, "unsafe_ally", now) end
			end
		end
	end
	local sent
	if side then sent = H.order_cast_target(me, q, blocker, false)
	else sent = H.order_cast_pos(me, q, plan.cast_x, plan.cast_y, bz, false) end
	local ping = H.get_ping()
	if not sent then
		s.kick_until = now + 0.35 + ping
		return kick_skip(s, blocker, "refused", now)
	end
	s.next_order_at, s.kick_until, s.peel = now + 0.07 + ping, now + 1.25 + 2*ping, nil
	H.trace("escape_q", NPC.GetUnitName(blocker), "CAST", side and "kick_blocker_u" or "kick_blocker", now)
	return true
end

function H.tick_escape(me, now)
	if not me or not now then return end
	H.get_es_abilities(me)
	state.active_mode = "ESCAPE"
	local s = state.escape
	if (s.lift or s.wind_source) and escape_air(me, now) then return end
	if H.is_stunned_or_hexed(me) or H.is_self_channelling(me) or H.has_state_safe(me, "MODIFIER_STATE_INVULNERABLE")
		or H.has_state_safe(me, "MODIFIER_STATE_OUT_OF_GAME") or NPC.HasModifier(me, "modifier_wind_waker")
		or NPC.HasModifier(me, "modifier_eul_cyclone") or NPC.HasModifier(me, "modifier_item_forcestaff_active") then return end
	if cfg.items_enable and s.hp_at ~= now then H.track_escape_hp(me, now) end
	local mx, my, mz = H.get_xyz(me)
	if not mx then
		return
	end
	local mana = (NPC and type(NPC.GetMana) == "function") and NPC.GetMana(me) or 0
	local w = state.ab.w
	if state.roll.watching or H.is_ab_in_phase(w) then
		local pursuer, distance = H.escape_threat(me, mx, my, 600)
		if pursuer and not state.roll.moving then
			local px, py = H.predict_pos(pursuer, 0.3, now)
			local closing = px and H.dist2d_xy(mx, my, px, py) + 35 < distance
			local x, y = H.get_xyz(pursuer)
			local aimed = x and escape_aim(me, pursuer, now, mx, my, x, y, distance)
			if (distance <= 250 and aimed ~= false) or closing or aimed then
				H.try_use_immediate_buffs(me, pursuer, distance, now, mana, false, true, true, "escape")
			end
		end
		return
	end
	if H.is_rolling(me) then
		return
	end
	if H.is_ab_in_phase(state.ab.q) or H.is_ab_in_phase(state.ab.e) or H.is_ab_in_phase(state.ab.d)
		or H.is_ab_in_phase(state.ab.r) or H.is_ab_in_phase(state.ab.f) then return end
	if now < H.max_cast_lock_until() or now < state.escape.next_order_at then
		return
	end
	local my_team = Entity.GetTeamNum(me)
	local edx, edy = escape_direction(me, mx, my)
	if edx == 0 and edy == 0 then return end
	local hp_pct = H.get_hp_pct(me)
	local use_items = cfg.items_enable and not H.is_muted(me)
	local rooted = H.is_rooted(me)
	local tethered = H.has_state_safe(me, "MODIFIER_STATE_TETHERED")
	if use_items and rooted then
		local hb = cfg.neutrals_enable and H.is_neutral_enabled("item_heavy_blade") and H.find_hero_item(me, "item_heavy_blade") or nil
		if hb and H.is_item_ready(me, hb, mana, false) and H.order_cast_pos(me, hb, mx, my, mz, false) then
			s.next_order_at = now + 0.12 + H.get_ping()
			H.trace("escape_dispel", "self", "CAST", "heavy_blade", now)
			return
		end
		local disp = H.is_combo_item_enabled("item_disperser") and H.find_hero_item(me, "item_disperser") or nil
		if disp and H.is_item_ready(me, disp, mana, false) and H.order_cast_target(me, disp, me, false) then
			s.next_order_at = now + 0.12 + H.get_ping()
			H.trace("escape_dispel", "self", "CAST", "disperser", now)
			return
		end
		local grv = (not H.in_reapplying_root(me)) and H.is_combo_item_enabled("item_guardian_greaves") and H.find_hero_item(me, "item_guardian_greaves") or nil
		if grv and H.is_item_ready(me, grv, mana, false) and H.order_cast_no_target(me, grv, now, false) then
			s.next_order_at = now + 0.12 + H.get_ping()
			H.trace("escape_dispel", "self", "CAST", "greaves", now)
			return
		end
		local bkb = cfg.items_enable and H.is_combo_item_enabled("item_black_king_bar") and H.find_hero_item(me, "item_black_king_bar") or nil
		if bkb and (not H.is_debuff_immune(me)) and H.is_item_ready(me, bkb, mana, false) and H.order_cast_no_target(me, bkb, now, false) then
			s.next_order_at = now + 0.12 + H.get_ping()
			H.trace("escape_dispel", "self", "CAST", "bkb", now)
			return
		end
		local mh = cfg.neutrals_enable and H.is_neutral_enabled("item_minotaur_horn") and H.find_hero_item(me, "item_minotaur_horn") or nil
		if mh and (not H.is_debuff_immune(me)) and H.is_item_ready(me, mh, mana, false) and H.order_cast_no_target(me, mh, now, false) then
			s.next_order_at = now + 0.12 + H.get_ping()
			H.trace("escape_dispel", "self", "CAST", "minotaur_horn", now)
			return
		end
		local lotus = cfg.items_enable and H.is_combo_item_enabled("item_lotus_orb") and H.find_hero_item(me, "item_lotus_orb") or nil
		if lotus and (not NPC.HasModifier(me, "modifier_item_lotus_orb_active")) and H.is_item_ready(me, lotus, mana, false) and H.order_cast_target(me, lotus, me, false) then
			s.next_order_at = now + 0.12 + H.get_ping()
			H.trace("escape_dispel", "self", "CAST", "lotus", now)
			return
		end
	end

	local w_cost = H.ability_mana(w, 50)
	local w_ready = not H.is_silenced(me) and not rooted and not tethered and (not s.roll_until or now >= s.roll_until)
		and escape_spell(w, mana, w_cost)
	local can_blink = use_items and not rooted and not tethered and H.is_combo_item_enabled("item_blink")
	local early_blink = can_blink and (not w_ready or hp_pct < 0.35 or (s.after and now < s.after))
	if early_blink and escape_blink(me, mx, my, mz, edx, edy, now, mana) then return end
	local save_dx, save_dy = edx, edy
	local w_spec = H.get_w_spec(me, w)
	local blocker, b_dist, blocked
	if w_ready then
		edx, edy, blocker, b_dist, blocked = H.escape_lane(me, mx, my, edx, edy, w_spec, now)
	else
		local cd = w and Ability.GetCooldown and Ability.GetCooldown(w)
		if cd and cd > 0 then H.hud_hint("W", "cooldown", me, now, cd) end
		if cfg.escape_kick_blocker then
			blocker, b_dist = H.find_roll_bodyblocker(me, mx, my, mx + edx * 350, my + edy * 350, nil, w_spec.radius, my_team)
		end
	end
	if s.peel and s.peel.expires < now then s.peel = nil end
	if blocker then
		if escape_kick(me, blocker, mx, my, edx, edy, now, mana, w_ready and w_cost or 0, w_spec.radius) then return end
	elseif not w_ready and s.peel and escape_kick(me, s.peel.enemy, mx, my, edx, edy, now, mana, 0, w_spec.radius, s.peel) then
		return
	end
	if w_ready and blocked and (not blocker or b_dist > w_spec.radius + H.get_hull(blocker)) then
		local x, y, _, _, unsafe = H.escape_lane(me, mx, my, save_dx, save_dy, w_spec, now, true)
		edx, edy, blocked = x, y, unsafe
	end
	if w_ready and blocked then
		H.hud_hint("W", "blocked", blocker, now, 0)
	elseif w_ready then
		local stone_w = math.max(80, w_spec.radius - 20)
		local ex = H.find_stone_on_segment(mx, my, mx + edx * 420, my + edy * 420, stone_w, true, now)
		local need_rock = (ex == nil) and (H.get_stone_charges(me) >= 1) and H.is_ability_ready(state.ab.d, 0)
		local tx_r = mx + edx * 1200
		local ty_r = my + edy * 1200
		if H.order_cast_pos(me, w, tx_r, ty_r, mz, false) then
			H.start_roll_watch(me, tx_r, ty_r, nil, need_rock, now, false, (ex ~= nil or need_rock), 0, { kind = "escape" })
			s.next_order_at, s.roll_until = now + 0.08, now + 0.65 + 2*H.get_ping()
			H.trace("escape_w", "out", "CAST", need_rock and "rock_escape" or "roll_escape", now)
			return
		end
	end

	if can_blink and not early_blink and escape_blink(me, mx, my, mz, save_dx, save_dy, now, mana) then return end
	if use_items and escape_saves(me, mx, my, mz, save_dx, save_dy, now, mana, hp_pct, rooted, can_blink) then return end
	local covered = (s.cloak and now < s.cloak) or NPC.HasModifier(me, "modifier_item_glimmer_cape_fade")
		or H.has_state_safe(me, "MODIFIER_STATE_INVISIBLE")
	if use_items and cfg.neutrals_enable and not covered then
		local cup = H.is_neutral_enabled("item_kobold_cup") and H.find_hero_item(me, "item_kobold_cup") or nil
		if cup and H.is_item_ready(me, cup, mana, false) and H.order_cast_no_target(me, cup, now, false) then
			state.escape.next_order_at = now + 0.04
			return
		end
		if not H.is_rooted(me) then
			local pogo = H.is_neutral_enabled("item_pogo_stick") and H.find_hero_item(me, "item_pogo_stick") or nil
			if pogo and H.is_item_ready(me, pogo, mana, false) and NPC and type(NPC.FindRotationAngle) == "function" then
				local ang = NPC.FindRotationAngle(me, Vector(mx + edx * 400, my + edy * 400, mz))
				if type(ang) == "number" and math.abs(ang) <= 0.35 and H.order_cast_no_target(me, pogo, now, false) then
					state.escape.next_order_at = now + 0.05
					return
				end
			end
			if hp_pct < 0.45 then
				local flk = H.is_neutral_enabled("item_flicker") and H.find_hero_item(me, "item_flicker") or nil
				if flk and H.is_item_ready(me, flk, mana, false) and H.order_cast_no_target(me, flk, now, false) then
					state.escape.next_order_at = now + 0.05
					return
				end
			end
		end
	end

	if not rooted then
		local towers = retreat_towers()
		local x, y = retreat_vector(me, mx, my, mz, save_dx, save_dy, 600, now, 265, towers, 4)
		if not x then
			x, y = retreat_vector(me, mx, my, mz, save_dx, save_dy, 280, now, 160, towers, 4)
		end
		if x then H.order_move_pos(me, x, y, mz) end
	end
	s.next_order_at = now + 0.06
end
end

function H.on_particle_create(data)
	H.zone_particle(data)
	if not cfg.timed_stasis or not data or data.index == nil then
		return
	end
	local raw = (type(data.name) == "string" and data.name ~= "") and data.name or data.fullName
	if type(raw) ~= "string" or raw == "" then
		return
	end
	local lfn = raw:lower()
	local is_tp = (lfn:find("teleport_end", 1, true) ~= nil) and (lfn:find("courier", 1, true) == nil)
	local is_aegis = (lfn:find("aegis_respawn", 1, true) ~= nil) or (lfn:find("reincarnate", 1, true) ~= nil)
	if (not is_tp) and (not is_aegis) then
		return
	end
	local me = Heroes and type(Heroes.GetLocal) == "function" and Heroes.GetLocal() or nil
	if not me then
		return
	end
	local my_team = Entity.GetTeamNum(me)
	local ent = data.entity or data.entityForModifiers
	if ent and Entity.IsEntity(ent) then
		if Entity.GetTeamNum(ent) == my_team then
			return
		end
		if NPC and type(NPC.IsCourier) == "function" and NPC.IsCourier(ent) == true then
			return
		end
	end
	local now = (GameRules and type(GameRules.GetGameTime) == "function") and GameRules.GetGameTime() or 0
	local pos = nil
	if data.position and data.position.x ~= nil and data.position.y ~= nil then
		pos = { x = data.position.x, y = data.position.y, z = data.position.z or 0 }
	elseif is_aegis and ent and Entity.IsEntity(ent) then
		local ex, ey, ez = H.get_xyz(ent)
		if ex then
			pos = { x = ex, y = ey, z = ez or 0 }
		end
	end
	local hero = (ent and Entity.IsEntity(ent) and Entity.IsHero(ent)) and ent or nil
	if is_tp then
		state.util.tp_spots[data.index] = { pos = pos, hero = hero, created_at = now, timeout = now + 15.0, fired = false, kind = "tp" }
	else
		state.util.aegis_spots[data.index] = { pos = pos, hero = hero, created_at = now, timeout = now + 10.0, fired = false, kind = "stasis" }
	end
end

function H.on_particle_update(data)
	H.zone_update(data)
	if not data or data.index == nil or data.controlPoint ~= 0 or not data.position then
		return
	end
	local rec = state.util.tp_spots[data.index] or state.util.aegis_spots[data.index]
	if rec and data.position.x ~= nil and data.position.y ~= nil then
		rec.pos = { x = data.position.x, y = data.position.y, z = data.position.z or 0 }
	end
end

function H.on_particle_update_fallback(data)
	H.on_particle_update(data)
end

function H.on_particle_update_entity(data)
	H.zone_update(data)
	if not data or data.index == nil then
		return
	end
	local idx = data.index
	local rec = state.util.tp_spots[idx] or state.util.aegis_spots[idx]
	if not rec then
		return
	end
	if data.entity and Entity.IsEntity(data.entity) then
		local me = Heroes and type(Heroes.GetLocal) == "function" and Heroes.GetLocal() or nil
		local my_team = me and Entity.GetTeamNum(me) or nil
		if (my_team ~= nil and Entity.GetTeamNum(data.entity) == my_team) or (NPC and type(NPC.IsCourier) == "function" and NPC.IsCourier(data.entity) == true) then
			state.util.tp_spots[idx] = nil
			state.util.aegis_spots[idx] = nil
			return
		end
		if Entity.IsHero(data.entity) then
			if rec.hero and rec.hero ~= data.entity then rec.ambiguous = true end
			rec.hero = data.entity
		end
	end
	if data.controlPoint == 0 and data.position and data.position.x ~= nil and data.position.y ~= nil then
		rec.pos = { x = data.position.x, y = data.position.y, z = data.position.z or 0 }
	end
end

function H.on_particle_destroy(data)
	if data then H.zone_destroy(data.index) end
	if not data or data.index == nil then
		return
	end
	local idx = data.index
	local rec = state.util.tp_spots[idx]
	state.util.tp_spots[idx], state.util.aegis_spots[idx] = nil, nil
	local r = state.roll
	if not rec or not rec.fired or rec.fired_by ~= "w" or not rec.pos or not r.watching or r.manual
		or not rec.roll_start_at or r.start_at ~= rec.roll_start_at or H.dist2d_xy(r.aim_x, r.aim_y, rec.pos.x, rec.pos.y) > 30 then return end
	local now, me = GameRules.GetGameTime(), Heroes.GetLocal()
	if not me or not Entity.IsEntity(me) or not Entity.IsAlive(me) then return end
	if rec.hero and H.is_valid_enemy_hero(rec.hero, Entity.GetTeamNum(me)) then
		local hx, hy = H.get_xyz(rec.hero)
		if hx and H.dist2d_xy(hx, hy, rec.pos.x, rec.pos.y) <= 140 then
			rec.arrived = true
			return
		end
	end
	if rec.end_at and now < rec.end_at - 0.30 then
		rec.cancelled = true
		r.watching = false
		if cfg.roll_cast_guard and not Input.IsInputCaptured() and not H.is_rolling(me) and not H.is_self_channelling(me)
			and H.is_ab_in_phase(state.ab.w) and H.order_stop(me) then
			r.stop_sent_at = now
		end
	end
end

function H.observed_end(hero, modifier)
	if not NPC.GetModifier or not Modifier or not Modifier.GetDieTime then return nil end
	local mod = NPC.GetModifier(hero, modifier)
	local die = mod and Modifier.GetDieTime(mod)
	if type(die) == "number" and die > 0 then return die end
	return nil
end

local channel_specs = {
	enigma_black_hole = { rank = 6, duration = 4 },
	bane_fiends_grip = { rank = 5, duration = 4.75, step = 0.5, grab = true },
	pudge_dismember = { rank = 5, duration = 2.75, grab = true },
	primal_beast_pulverize = { rank = 5, duration = 2.3, grab = true },
	shadow_shaman_shackles = { rank = 4, grab = true },
	witch_doctor_death_ward = { rank = 4, duration = 8 },
	crystal_maiden_freezing_field = { rank = 4, duration = 10 },
}
local interrupt_ids = { "item_sheepstick", "item_cyclone", "item_wind_waker" }

function H.get_enemy_channel_info(e, now, spells_only)
	if not e or not NPC then
		return nil, false, nil
	end
	if type(NPC.GetChannellingAbility) == "function" then
		local cab = NPC.GetChannellingAbility(e)
		if cab and Entity and Entity.IsAbility(cab) then
			local ch_ok = true
			if Ability and type(Ability.IsChannelling) == "function" then
				ch_ok = Ability.IsChannelling(cab) == true
			end
			if ch_ok then
				local nm = (Ability and type(Ability.GetName) == "function") and (Ability.GetName(cab) or "") or ""
				if nm ~= "" and not K.IGNORED_CHANNELS[nm] then
					local is_it = (nm:sub(1, 5) == "item_")
					local rem = nil
					if nm == "item_tpscroll" and type(NPC.GetModifier) == "function" and Modifier and type(Modifier.GetDieTime) == "function" then
						local mod = NPC.GetModifier(e, K.MOD_TP)
						local die = mod and Modifier.GetDieTime(mod) or 0
						if type(die) == "number" and die > now then
							rem = die - now
						end
					end
					local spec = channel_specs[nm]
					local start = spec and Ability.GetChannelStartTime and Ability.GetChannelStartTime(cab)
					if spec and spec.duration and type(start) == "number" and start > 0 and start <= now then
						local level = math.max(1, Ability.GetLevel(cab) or 1)
						local base = spec.duration + (spec.step or 0) * (level - 1)
						local dur = H.ab_val(cab, "AbilityChannelTime", H.ab_val(cab, "channel_time", base))
						rem = start + dur - now
					end
					return nm, is_it, rem, start
				end
				return nil, false, nil
			end
		end
	end
	if NPC.HasModifier and NPC.HasModifier(e, "modifier_primal_beast_pulverize_self") then
		local die = H.observed_end(e, "modifier_primal_beast_pulverize_self")
		if not die or die > now then return "primal_beast_pulverize", false, die and die - now end
	end
	if spells_only then return nil, false, nil end
	if type(NPC.HasModifier) == "function" and NPC.HasModifier(e, K.MOD_TP) == true then
		local rem = nil
		if type(NPC.GetModifier) == "function" and Modifier and type(Modifier.GetDieTime) == "function" then
			local mod = NPC.GetModifier(e, K.MOD_TP)
			local die = mod and Modifier.GetDieTime(mod) or 0
			if type(die) == "number" and die > now then
				rem = die - now
			end
		end
		return "item_tpscroll", true, rem
	end
	if type(NPC.GetItem) == "function" and Ability and type(Ability.IsChannelling) == "function" then
		local items = K.SELF_CHANNEL_ITEMS
		for i = 1, #items do
			local it = NPC.GetItem(e, items[i], true)
			if it and Ability.IsChannelling(it) == true then
				return items[i], true, nil
			end
		end
	end
	return nil, false, nil
end

local function grab_sources(hs, me, team, now)
	local by_caster
	for i = 1, #hs do
		local ally = hs[i]
		if save_cursor_hero(me, ally, team, true) then
			local rec = H.grab_info(ally, team, now)
			if rec and rec.caster then
				by_caster = by_caster or {}
				by_caster[rec.caster] = rec
			end
		end
	end
	return by_caster
end

local function same_interrupt(rec, target, name, start, rem, now)
	if not rec or rec.target ~= target or rec.name ~= name or now < rec.at then return false end
	if start and start > 0 and rec.start and rec.start > 0 then return math.abs(start - rec.start) < 0.04 end
	if rem and rec.ends then return math.abs(now + rem - rec.ends) < 0.18 end
	return now < (rec.ends and rec.ends + 0.30 or rec.at + 10)
end

function H.grab_already_handled(grab, now)
	local done = state.util.grip_done and state.util.grip_done[grab.caster]
	if not done or (done.ally and grab.ally ~= done.ally) or not (done.controlled or done.cancelled) then return false end
	local name, _, _, start = H.get_enemy_channel_info(grab.caster, now, true)
	if not same_interrupt(done, grab.caster, grab.name, start, grab.rem, now) then return false end
	if done.cancelled then return not state.active_mode end
	if not name then
		local cc = H.get_unit_cc_rem(grab.caster, now)
		return cc.silence_rem > 0 or cc.hard_cc_rem > 0 or NPC.HasModifier(grab.caster, "modifier_earth_spirit_geomagnetic_grip_debuff")
	end
	return false
end

local function live_stone(ent)
	return ent and Entity.IsEntity(ent) and Entity.IsAlive(ent) and not Entity.IsDormant(ent)
		and NPC.GetUnitName(ent) == K.STONE_UNIT
end

local function new_grip_stone(me, rec, now)
	if state.stones.scan_at ~= now then H.refresh_stones(me, now) end
	local best, gap = nil, 90.01
	local function consider(ent)
		if not rec.old[ent] and live_stone(ent) then
			local x, y = H.get_xyz(ent)
			local d = x and H.dist2d_xy(x, y, rec.x, rec.y)
			if d and d < gap then best, gap = ent, d end
		end
	end
	for i = 1, state.stones.n do consider(state.stones.list[i].ent) end
	if not best and NPCs.InRadius and NPCs.GetAll and (rec.scans or 0) < 2
		and now >= (rec.scan_after or rec.at + H.get_ping() + 0.10) then
		rec.scans = (rec.scans or 0) + 1
		rec.scan_after = math.min(rec.until_at - 0.045, rec.at + 0.26 + H.get_ping())
		local units = NPCs.GetAll()
		if units then for i = 1, #units do consider(units[i]) end end
		if best then rec.full_scan = true end
	end
	return best
end

local function grip_trace(rec, why, now, cd, mana)
	if not cfg.debug_trace then return end
	H.trace("grip_check", NPC.GetUnitName(rec.target), "OBS", why, now,
		string.format(" channel=%s try=%d age_ms=%.0f cd=%.2f mana_delta=%.0f phase=%d e_ms=%.0f source=%s", rec.name, rec.tries,
			(now - rec.at)*1000, cd or 0, (rec.mana or mana or 0) - (mana or rec.mana or 0), rec.phase and 1 or 0,
			rec.sent_at and (now - rec.sent_at)*1000 or -1, rec.ally and "ally" or rec.full_scan and "all" or rec.stone and "near" or "waiting"))
end

local function close_grip(rec, now, reason, cd, mana)
	local u = state.util
	u.check_interrupt, u.last_until, u.next_order_at = nil, now, now
	u.grip_done = u.grip_done or {}
	local manual = reason:sub(1,7) == "manual_" or reason == "mode_move"
	u.grip_done[rec.target] = { target = rec.target, name = rec.name, start = rec.start, at = rec.at, ends = rec.ends,
		ally = rec.hold and rec.hold.ally, cancelled = manual, controlled = rec.silence_at ~= nil }
	grip_trace(rec, reason, now, cd, mana)
	return false
end

local function cast_grip(me, rec, now, rem)
	local ab, u = state.ab.e, state.util
	local es, ping = H.get_e_spec(me, ab), H.get_ping()
	local sx, sy, sz, travel, contact
	if rec.ally then
		travel = rec.travel
	else
		if not live_stone(rec.stone) then return close_grip(rec, now, "stone_lost") end
		sx, sy, sz = H.get_xyz(rec.stone)
		local mx, my = H.get_xyz(me)
		local tx, ty = H.get_xyz(rec.target)
		if not sx or not mx or not tx then return close_grip(rec, now, "missing_position") end
		local dx, dy, dist = H.unit_dir(mx - sx, my - sy)
		local miss = H.point_to_seg_dist(tx, ty, sx, sy, mx, my)
		if dist > es.stone_range or dist < 70 or miss > es.radius - 10 then
			return close_grip(rec, now, "stone_off_line")
		end
		local along = math.max(0, (tx-sx)*dx + (ty-sy)*dy)
		local pad = math.sqrt(math.max(0, (es.radius-20)^2 - miss*miss))
		travel = es.cast_point + ping + along / es.pull_speed
		contact = es.cast_point + ping + math.max(0, along - pad) / es.pull_speed
	end
	if rem and rem < (contact or travel) + 0.04 then return close_grip(rec, now, "late") end
	rec.tries, rec.sent_at, rec.mana = rec.tries + 1, now, NPC.GetMana(me) or 0
	rec.phase, rec.old, rec.flight = false, nil, math.max(0, travel - es.cast_point - ping)
	local sent
	if rec.ally then sent = H.order_cast_target(me, ab, rec.ally, false)
	else sent = H.order_cast_pos(me, ab, sx, sy, sz, false) end
	local why = rec.ally and "pull_through" or rec.tries > 1 and "retry_same_stone" or rec.dropped and "observed_stone" or "reuse_e"
	H.trace("interrupt_e", NPC.GetUnitName(rec.target), sent and "CAST" or "SKIP", sent and why or "refused", now,
		cfg.debug_trace and string.format(" try=%d queue=0 age_ms=%.0f eta=%.2f", rec.tries, (now-rec.at)*1000, travel) or nil)
	rec.review_at = now + (sent and (es.cast_point + 2*ping + 0.13) or 0.05)
	rec.until_at = sent and math.max(now + travel + 0.12, rec.review_at) or rec.review_at
	u.last_until, u.next_order_at = rec.until_at, now + 0.04
	rec.move_until = nil
	if sent then
		if rec.grab and not rec.mode and not state.active_mode then
			rec.move_until = now + math.min(0.30, es.cast_point + ping + 0.14)
			rec.serial = state.orders.serial
		end
		u.cast_lock_until = now + es.cast_point + ping + 0.04
		H.hud_hint("E", "interrupt", rec.target, now, 0)
	end
	return true
end

local function start_grip(me, now, pick)
	local u, cmd = state.util, pick.cmd
	local rec = { target = pick.target, name = pick.name, start = pick.start, hold = pick.hold, at = now,
		ends = pick.rem and now + pick.rem, revision = state.orders.revision or 0, mode = state.active_mode,
		grip = true, grab = (channel_specs[pick.name] and channel_specs[pick.name].grab)
			or (pick.name == "enigma_black_hole" and pick.hold ~= nil), tries = 0,
		ally = cmd.ally, stone = cmd.stone, dropped = cmd.need_stone, travel = cmd.travel_t }
	if cmd.need_stone then
		rec.old, rec.x, rec.y = {}, cmd.stone_x, cmd.stone_y
		for i = 1, state.stones.n do rec.old[state.stones.list[i].ent] = true end
		if not H.place_stone(me, rec.x, rec.y, pick.z, now, cfg.stone_reserve or 1, false) then return false end
		rec.until_at = now + math.min(0.70, 0.34 + 2 * H.get_ping())
		u.last_until, u.next_order_at = rec.until_at, now + 0.03
	end
	u.check_interrupt = rec
	u.last_channel, u.last_name, u.last_start, u.last_kind = rec.target, rec.name, rec.start, "E"
	u.last_end, u.last_revision = rec.ends, rec.revision
	if cfg.debug_trace then
		H.trace("interrupt_plan", NPC.GetUnitName(rec.target), "OBS", rec.name, now,
			string.format(" kind=E eta=%.2f rem=%.2f victim=%s wait_stone=%d moving=%d", pick.delay, pick.rem or -1,
				pick.hold and NPC.GetUnitName(pick.hold.ally) or "unknown", cmd.need_stone and 1 or 0,
				state.orders.idle_move and now - state.orders.last_manual_at < 0.20 and 1 or 0))
	end
	if cmd.need_stone then return true end
	return cast_grip(me, rec, now, pick.rem)
end

local function advance_grip(me, rec, now, mode, blocked, rem)
	local e = state.ab.e
	if not e or not Entity.IsAbility(e) then return close_grip(rec, now, "ability_lost") end
	local cd = Ability.GetCooldown and Ability.GetCooldown(e) or 0
	local mana = NPC.GetMana(me) or 0
	local function finish(why) return close_grip(rec, now, why, cd, mana) end
	if state.orders.q_input then return finish("manual_q") end
	if rec.revision ~= (state.orders.revision or 0) then return finish(state.orders.override_why or "manual_order") end
	if not cfg.auto_interrupt then return finish("disabled") end
	if mode and mode ~= "SAVE" and mode ~= "COMBO" then return finish("mode_change") end
	if mode == "SAVE" and cfg.save_mode == 2 and ui.save_key:IsDown() then return finish("manual_statue") end
	if rec.mode and not mode then return finish("released") end
	if mode == "COMBO" and (not cfg.combat_interrupt or not H.is_ab_enabled(K.AB_E)) then return finish("combo_disabled") end
	if mode == "SAVE" and state.auto_target and (not rec.hold or state.auto_target ~= rec.hold.ally) then
		return finish("different_ally")
	end
	local cc = H.get_unit_cc_rem(rec.target, now)
	local named = NPC.HasModifier(rec.target, "modifier_earth_spirit_geomagnetic_grip_debuff")
	if named or (rec.sent_at and (cc.silence_rem > 0 or cc.hard_cc_rem > 0)) then
		if not rec.silence_at then
			rec.silence_at = now
			grip_trace(rec, named and "silence_observed" or cc.silence_rem > 0 and "silence_state" or "control_state", now, cd, mana)
		end
		if now - rec.silence_at < 0.2 + H.get_ping() then
			rec.until_at, state.util.last_until = now + 0.12, now + 0.12
			return mode ~= "SAVE"
		end
		return finish("channel_state_stale")
	end
	if cc.is_bkb or cc.is_invuln or cc.hard_cc_rem > 0 or cc.silence_rem > 0 or H.is_debuff_immune(rec.target) then
		return finish("no_longer_interruptible")
	end
	local phase = H.is_ab_in_phase(e)
	if rec.sent_at then
		if phase then rec.phase = true end
		if not rec.used and (cd > 0 or (rec.phase and not phase and rec.mana - mana >= H.ability_mana(e,75)*0.75)
			or (live_stone(rec.stone) and NPC.HasModifier(rec.stone, "modifier_earth_spirit_geomagnetic_grip"))) then
			rec.used = true
			rec.until_at = math.max(rec.until_at, now + rec.flight + 0.08)
			state.util.last_until = rec.until_at
			grip_trace(rec, "cast_observed", now, cd, mana)
		end
		if rec.used then
			if now < rec.until_at then return mode ~= "SAVE" end
			H.trace("interrupt_check", NPC.GetUnitName(rec.target), "OBS", "still_channeling", now)
			return finish("cast_without_interrupt")
		end
		if now < rec.review_at then return mode ~= "SAVE" end
		if phase and now < rec.until_at + 0.28 then return true end
		if rec.tries >= 2 or rec.ally or now > rec.until_at + 0.28 then return finish("cast_unconfirmed") end
		if state.orders.grip_move == rec then
			rec.move_until = math.min(rec.move_until, now)
			return true
		end
	elseif not rec.stone then
		if now <= rec.at then return true end
		if now > rec.until_at then return finish("stone_timeout") end
		rec.stone = new_grip_stone(me, rec, now)
		if not rec.stone then return mode ~= "SAVE" end
		grip_trace(rec, "stone_observed", now, cd, mana)
	end
	if cd > 0 or mana < H.ability_mana(e,75) or H.is_self_channelling(me)
		or state.roll.watching or H.is_rolling(me) then return finish("not_ready") end
	if blocked or phase or H.is_silenced(me) or H.is_stunned_or_hexed(me) or H.is_ab_in_phase(state.ab.q) or H.is_ab_in_phase(state.ab.w)
		or H.is_ab_in_phase(state.ab.r) or H.is_ab_in_phase(state.ab.f) or now < H.max_cast_lock_until()
		or not H.is_ability_ready(e, mana) then
		if now >= rec.until_at then return finish("busy") end
		return true
	end
	return cast_grip(me, rec, now, rem)
end

function H.interrupt_pending(me, now, mode, blocked)
	local u = state.util
	local rec = u.check_interrupt
	if not rec then return false end
	if now < rec.at or not H.is_valid_enemy_hero(rec.target, Entity.GetTeamNum(me)) then
		u.check_interrupt = nil
		return false
	end
	local name, _, rem, start = H.get_enemy_channel_info(rec.target, now, true)
	local hold = rec.hold
	local missing = not hold
	if not hold and channel_specs[rec.name] and channel_specs[rec.name].grab and (not name or name == rec.name) then
		local sources = grab_sources(H.heroes(), me, Entity.GetTeamNum(me), now)
		hold = sources and sources[rec.target]
		if hold and hold.name == rec.name then rec.hold = hold else hold = nil end
	end
	if hold and Entity.IsEntity(hold.ally) and Entity.IsAlive(hold.ally) and not Entity.IsDormant(hold.ally) then
		local live = H.grab_info(hold.ally, Entity.GetTeamNum(me), now)
		if live and live.caster == rec.target and live.name == rec.name and (not name or name == rec.name) then
			name, rem = live.name, live.rem or rem
			if missing and live.rem then
				rec.ends = now + live.rem
				u.last_end = rec.ends
			end
		end
	end
	if not name and rec.grab and not rec.sent_at and now < rec.until_at and rec.mode == mode
		and cfg.auto_interrupt and rec.revision == (state.orders.revision or 0) and not state.orders.q_input then
		rec.missing_at = rec.missing_at or now
		if now - rec.missing_at < 0.075 then return true end
	end
	rec.missing_at = nil
	local same = same_interrupt(rec, rec.target, name, start, rem, now)
	if same and rec.grip then return advance_grip(me, rec, now, mode, blocked, rem or (rec.ends and rec.ends - now)) end
	if not same or now >= rec.until_at then
		if not name and rec.sent_at and rec.name == "enigma_black_hole" then
			state.save.hole_caster, state.save.hole_at = rec.target, now
		end
		u.check_interrupt = nil
		if not same then u.last_channel = nil end
		if rec.grip and not rec.silence_at then
			local silenced = NPC.HasModifier(rec.target, "modifier_earth_spirit_geomagnetic_grip_debuff")
			local general = rec.sent_at and H.get_unit_cc_rem(rec.target, now).silence_rem > 0
			local cd = state.ab.e and Entity.IsAbility(state.ab.e) and Ability.GetCooldown and Ability.GetCooldown(state.ab.e) or 0
			grip_trace(rec, silenced and "silence_observed" or general and "silence_state" or "channel_ended", now, cd, NPC.GetMana(me) or 0)
		end
		H.trace("interrupt_check", NPC.GetUnitName(rec.target), "OBS", same and "still_channeling" or "no_longer_observed", now)
		return false
	end
	return not mode or mode == "COMBO"
end

function H.pick_interrupt(me, now, combo, rescue, move_only)
	local mx, my = H.get_xyz(me)
	if not mx then return nil end
	local team, mana = Entity.GetTeamNum(me), NPC.GetMana(me) or 0
	local ping, reserve = H.get_ping(), cfg.stone_reserve or 1
	local spell = not H.is_silenced(me)
	local roll_only = rescue and rescue.roll
	local function ready(ab, cost)
		return spell and H.is_ability_ready(ab, mana) and not H.is_ab_in_phase(ab)
			and (not Ability.GetCooldown or (Ability.GetCooldown(ab) or 0) <= 0) and mana >= H.ability_mana(ab, cost)
	end
	local use_e = not roll_only and ready(state.ab.e, 75) and (not combo or H.is_ab_enabled(K.AB_E))
	local use_q = not move_only and (not combo or H.is_ab_enabled(K.AB_Q)) and not roll_only and cfg.save_allow_q and ready(state.ab.q, 100)
	local use_w = not move_only and not combo and (not rescue or roll_only) and not H.is_rooted(me) and not H.is_rolling(me) and ready(state.ab.w, 50)
	local use_items = not move_only and not combo and not roll_only and cfg.items_enable and not H.is_muted(me)
	local allow_blade = not move_only and not roll_only and cfg.items_enable and H.is_combo_item_enabled("item_abyssal_blade")
		and (not combo or (cfg.auto_interrupt and cfg.combat_interrupt))
	if not use_e and not use_w and not use_items and not use_q and not (move_only and cfg.debug_trace)
		and not (allow_blade and H.find_hero_item(me, "item_abyssal_blade")) then return nil end
	local hs, u = H.heroes(), state.util
	local sources
	if not rescue then
		sources = grab_sources(hs, me, team, now)
	elseif not rescue.caster then
		if not rescue.unknown then return nil end
		for i = 1, #hs do
			local h = hs[i]
			if H.is_valid_enemy_hero(h, team) and H.get_enemy_channel_info(h, now, true) == rescue.name then
				if rescue.caster then rescue.caster = nil return nil end
				rescue.caster = h
			end
		end
		if not rescue.caster then return nil end
	end
	local best, score, tie
	local last_seen = false
	local function consider(tgt, name, rem, start, rank, kind, cmd, delay, price, tz)
		if rem and rem < delay + 0.05 then return end
		local key = NPC.GetUnitName(tgt) .. name .. kind
		local weight = rank * 100 - delay * 12 - price
		if rem then weight = weight + 3 / math.max(0.2, rem - delay) end
		if combo and not rem then weight = weight - 1000 end
		if not best or weight > score or (weight == score and key < tie) then
			best = { target = tgt, name = name, rem = rem, start = start, kind = kind, cmd = cmd, z = tz,
				delay = delay, hold = rescue or (sources and sources[tgt]) }
			score, tie = weight, key
		end
	end
	for i = 1, #hs do
		local tgt = hs[i]
		if (not rescue or tgt == rescue.caster) and H.is_valid_enemy_hero(tgt, team) then
			local name, item, rem, start = H.get_enemy_channel_info(tgt, now, combo or move_only)
			local hold = rescue or (sources and sources[tgt])
			if hold and (not name or name == hold.name) then
				name, rem = hold.name, hold.rem or rem
			end
			local spec = name and channel_specs[name]
			local done = u.grip_done and u.grip_done[tgt]
			if done and not same_interrupt(done, tgt, name, start, rem, now) then
				u.grip_done[tgt], done = nil, nil
			end
			if name and (not combo or spec) and (not move_only or (spec and spec.grab) or (rescue and name == "enigma_black_hole")) and (not rescue or name == rescue.name) then
				local same = u.last_channel == tgt and u.last_name == name
					and (rem or (start and start > 0) or now <= (u.last_until or 0) + 0.8)
					and (not start or start == u.last_start)
					and (not rem or not u.last_end or math.abs(now + rem - u.last_end) < 0.1)
				if same then last_seen = true end
				local grab = spec and spec.grab
				local closed = (done and done.cancelled and not state.active_mode) or same and ((state.orders.cancelled and (state.orders.revision or 0) ~= u.last_revision)
					or (now < (u.last_until or 0) and (grab or u.last_kind == "E")))
				local grip_spent = done ~= nil
				local tx, ty, tz = H.get_xyz(tgt)
				local cc = H.get_unit_cc_rem(tgt, now)
				if H.pending_control(tgt, now) then closed = true end
				if tx and allow_blade and not closed and not (same and u.last_kind == "item")
					and not H.is_linkens_protected(tgt) and not (grab and cc.silence_rem > 0)
					and not (not combo and not rescue and item and cfg.play_style == 2) then
					local blade = H.abyssal_candidate(me, tgt, cc, H.dist2d_xy(mx, my, tx, ty), now, mana, true)
					if blade then
						local delay = ping + (Ability.GetCastPoint and Ability.GetCastPoint(blade, true) or 0)
						local blade_price = (cc.is_bkb or H.is_debuff_immune(tgt)) and 0 or (grab and 5 or 9)
						consider(tgt, name, rem, start, spec and spec.rank or (item and 1 or 2), "item", blade, delay, blade_price, tz)
					end
				end
				if tx and not closed and not cc.is_bkb and not H.is_debuff_immune(tgt) and not cc.is_invuln
					and cc.hard_cc_rem <= 0 and not (grab and cc.silence_rem > 0) then
					local rank = spec and spec.rank or (item and 1 or 2)
					local dist = H.dist2d_xy(mx, my, tx, ty)
					if use_e and not item and cc.silence_rem <= 0 and not grip_spent then
						if state.stones.scan_at ~= now then H.refresh_stones(me, now) end
						local plan = H.calc_e_pull_plan(me, tgt, now, 0, reserve, nil, true)
						if rescue and name ~= "primal_beast_pulverize" and name ~= "enigma_black_hole" and (H.has_shard(me) or not plan.ok) then
							local a = rescue.ally
							local ax, ay = H.get_xyz(a)
							local es = H.get_e_spec(me, state.ab.e)
							if ax and not H.ally_pull_locked(a, H.get_unit_cc_rem(a, now)) and not H.is_petrified(a) then
								local dx, dy, d = H.unit_dir(mx - ax, my - ay)
								local gap = H.dist2d_xy(ax, ay, tx, ty)
								local along = (tx-ax)*dx + (ty-ay)*dy
								if d > 235 and d <= es.ally_range and dist > gap + 155 and along >= -15 and along <= d - 90
									and H.point_to_seg_dist(tx, ty, ax, ay, mx-dx*100, my-dy*100) <= es.radius - 25
									and H.pull_landing(me, a, now, tgt, true) then
									local eta = ping + es.cast_point + math.max(0, along - es.radius + 25) / es.ally_speed
									consider(tgt, name, rem, start, rank, "E", { ally = a, travel_t = eta }, eta, -1, tz)
								end
							end
						end
						if plan and plan.ok then
							consider(tgt, name, rem, start, rank, "E", plan, plan.need_stone and (0.18 + 2*ping + H.get_e_spec(me, state.ab.e).cast_point) or (plan.contact_t or plan.travel_t), 0, tz)
						end
					end
					if use_q and name == "primal_beast_pulverize" and (hold or NPC.HasModifier(tgt, "modifier_primal_beast_pulverize_self"))
						and not H.is_linkens_protected(tgt) and not (cfg.reflect_safe and H.is_spell_reflect_active(tgt))
						and not H.has_state_safe(tgt, "MODIFIER_STATE_CANNOT_BE_MOTION_CONTROLLED") then
						local qs = H.get_q_spec(me, state.ab.q)
						if dist > 1 and dist <= qs.cast_range and qs.unit_dist >= 220 and not (same and u.last_kind == "Q") then
							consider(tgt, name, rem, start, rank, "Q", state.ab.q, ping + 220 / math.max(qs.speed, 1) + 0.05, 4, tz)
						end
					end
					if use_w and (rem or (not grab and not (state.combo.blink_entry
						and (not state.combo.blink_entry.target or state.combo.blink_entry.target == tgt)))) and not (same and grab and u.last_kind == "W") and not H.target_in_zone(tgt) and not (hold and H.target_in_zone(hold.ally)) then
						local rock = not grab or dist > H.get_w_spec(me, state.ab.w).dist - 15
						local plan = H.predict_roll_aim(me, tgt, now, rock, reserve, grab and { fixed = true } or nil)
						if plan.ok then consider(tgt, name, rem, start, rank, "W", plan, plan.t_hit, 6, tz) end
					end
					if use_items and not (same and u.last_kind == "item") and not H.is_linkens_protected(tgt) and not (cfg.reflect_safe and H.is_spell_reflect_active(tgt)) then
						for k = 1, #interrupt_ids do
							local id = interrupt_ids[k]
							if H.is_combo_item_enabled(id) then
								local it, nm = H.find_hero_item(me, id)
								if H.is_item_ready(me, it, mana, false) and dist <= H.get_item_enemy_range(me, it, nm) + H.get_hull(tgt) - 10 then
									local delay = ping + (Ability.GetCastPoint and Ability.GetCastPoint(it, true) or 0)
									consider(tgt, name, rem, start, rank, "item", it, delay, 5 + k, tz)
								end
							end
						end
					end
				end
				if cfg.debug_trace and grab and not closed and not roll_only and (not best or best.target ~= tgt)
					and (not u.skip_at or now < u.skip_at or now - u.skip_at >= 0.60) then
					u.skip_at = now
					local why = cc.is_bkb and "immune" or cc.is_invuln and "invulnerable" or cc.hard_cc_rem > 0 and "controlled"
						or rem and rem < ping + 0.22 and "late" or not use_e and "e_unavailable" or "no_safe_plan"
					H.trace("interrupt", NPC.GetUnitName(tgt), "SKIP", why, now, " channel=" .. name)
				end
			end
		end
	end
	if not last_seen and not combo and not rescue then u.last_channel = nil end
	return best
end

function H.run_interrupt(me, now, pick)
	local target, cmd, u = pick.target, pick.cmd, state.util
	if pick.kind == "E" then
		return start_grip(me, now, pick)
	elseif pick.kind == "Q" then
		if not H.order_cast_target(me, cmd, target, false) then return false end
		H.trace("interrupt_q", NPC.GetUnitName(target), "CAST", pick.name, now)
	elseif pick.kind == "W" then
		if not H.order_cast_pos(me, state.ab.w, cmd.aim_x, cmd.aim_y, pick.z, false) then return false end
		local event = state.active_mode == "SAVE" and pick.hold and { kind = "save", ally = pick.hold.ally, mod = pick.hold.id } or nil
		H.start_roll_watch(me, cmd.aim_x, cmd.aim_y, target, cmd.use_rock and not cmd.existing_rock, now, false, cmd.use_rock, nil, event)
		H.trace("interrupt_w", NPC.GetUnitName(target), "CAST", pick.name, now)
	else
		if not H.order_cast_target(me, cmd, target, false) then return false end
		H.trace("interrupt_item", NPC.GetUnitName(target), "CAST", Ability.GetName(cmd), now)
	end
	local spec = channel_specs[pick.name]
	u.last_revision = state.orders.revision or 0
	u.last_channel, u.last_name, u.last_start, u.last_kind = target, pick.name, pick.start, pick.kind
	u.last_end = pick.rem and now + pick.rem
	u.last_until = now + 0.08
	if spec and spec.grab then
		u.last_until = now + pick.delay + 0.12
		u.check_interrupt = { target = target, name = pick.name, hold = pick.hold, start = pick.start,
			at = now, until_at = u.last_until, ends = u.last_end }
		if cfg.debug_trace then
			H.trace("interrupt_plan", NPC.GetUnitName(target), "OBS", pick.name, now,
				string.format(" kind=%s eta=%.2f rem=%.2f victim=%s", pick.kind, pick.delay, pick.rem or -1,
					pick.hold and NPC.GetUnitName(pick.hold.ally) or "unknown"))
		end
	end
	u.next_order_at = now + 0.08
	return true
end

function H.tick_auto_interrupt(me, now, move_only)
	if not cfg.auto_interrupt or not me or not now or Input.IsInputCaptured() then return false end
	local pick = H.pick_interrupt(me, now, false, nil, move_only)
	if pick then return H.run_interrupt(me, now, pick) end
	return false
end

function H.try_combo_interrupt(me, now)
	if not cfg.auto_interrupt or (not cfg.combat_interrupt and (cfg.hud_detail ~= 2 or not cfg.draw_enable or not cfg.draw_keybinds))
		or not me or not now or Input.IsInputCaptured() or H.is_stunned_or_hexed(me)
		or H.is_self_channelling(me) or H.is_rolling(me)
		or state.roll.watching or now < H.max_cast_lock_until() or now < state.combo.next_order_at
		or now < state.util.next_order_at then return false end
	H.ensure_es_abilities(me)
	local ab = state.ab
	if H.is_ab_in_phase(ab.w) or H.is_ab_in_phase(ab.q) or H.is_ab_in_phase(ab.e)
		or H.is_ab_in_phase(ab.r) or H.is_ab_in_phase(ab.f) then return false end
	local pick = H.pick_interrupt(me, now, true)
	if not pick then return false end
	if (not pick.rem and pick.kind ~= "item" and not channel_specs[pick.name].grab) or not cfg.combat_interrupt then
		if cfg.hud_detail == 2 and ((state.combo.focus and state.combo.focus.target)
			or (not state.combo.focus and H.acquire_target(me, { target = state.combo.target }))) then
			H.hud_hint("E", "channel", pick.target, now, 0)
		end
		return false
	end
	local old = state.combo.target
	if not H.acquire_target(me, state.combo) then return false end
	if old ~= state.combo.target then state.combo.chain = nil end
	state.active_mode = "COMBO"
	return H.run_interrupt(me, now, pick)
end

function H.try_fire_timed_landing(me, lx, ly, lz, rem, ent, spot_rec, now)
	local mx, my = H.get_xyz(me)
	if not mx then
		return false
	end
	local dist = H.dist2d_xy(mx, my, lx, ly)
	local u = state.util
	if state.orders.cancelled and u.landing_hero == ent and u.landing_at and math.abs(now + rem - u.landing_at) < 0.1 then return false end
	if ent and H.get_unit_cc_rem(ent, now).bkb_rem > rem then return false end
	if dist > 1650 or rem <= 0.05 or rem >= 5.0 then
		return false
	end
	local mana = (NPC and type(NPC.GetMana) == "function") and NPC.GetMana(me) or 0
	local ping = H.get_ping()
	local reserve = cfg.stone_reserve or 1
	local my_team = Entity.GetTeamNum(me)
	local w = state.ab.w
	local e = state.ab.e
	if (not H.is_rooted(me)) and H.is_ability_ready(w, mana) then
		local w_spec = H.get_w_spec(me, w)
		local udx, udy = H.unit_dir(lx - mx, ly - my)
		if udx == 0 and udy == 0 then udx = 1 end
		local hit_pad = w_spec.radius + (ent and H.get_hull(ent) or 24) - 15
		local ex = H.roll_stone_contact(mx, my, udx, udy, dist, w_spec, hit_pad, now)
		local use_r = (ex ~= nil) or (H.get_stone_charges(me) > reserve and H.is_ability_ready(state.ab.d, 0))
		local spd = use_r and w_spec.rock_speed or w_spec.speed
		local max_d = use_r and w_spec.rock_dist or w_spec.dist
		if dist <= (max_d + hit_pad) and not H.entry_blocked(me, mx + udx * max_d, my + udy * max_d, false, now) and not H.find_roll_bodyblocker(me, mx, my, lx, ly, ent, w_spec.radius, my_team, now, w_spec, spd, ex) then
			local t_hit = H.roll_contact_time(w_spec, dist, spd, hit_pad, ex)
			if rem <= (t_hit + 0.08) and rem >= math.max(0.12, t_hit - 0.14) then
				if H.order_cast_pos(me, w, lx, ly, lz or 0, false) then
					H.start_roll_watch(me, lx, ly, ent, (use_r and ex == nil), now, false, use_r, reserve, { kind = spot_rec and spot_rec.kind or "stasis", at = now + rem, rec = spot_rec })
					if spot_rec then
						spot_rec.fired = true
						spot_rec.fired_by = "w"
						spot_rec.roll_start_at = state.roll.start_at
					end
					state.util.next_order_at = now + 0.08
					u.landing_hero, u.landing_at = ent, now + rem
					H.trace("timed_w", ent and NPC.GetUnitName(ent) or "spot", "CAST", "landing", now)
					return true
				end
			end
		end
	end
	if H.is_ability_ready(e, mana) then
		local e_spec = H.get_e_spec(me, e)
		local d_range = H.get_d_range(me, state.ab.d)
		local e_range = math.min(e_spec.stone_range, d_range)
		if dist <= (e_range + e_spec.radius - 15) then
			local udx, udy = H.unit_dir(lx - mx, ly - my)
			if udx == 0 and udy == 0 then udx = 1 end
			local drop_d = math.min(dist + 130, e_range - 20)
			local sx, sy = mx + udx * drop_d, my + udy * drop_d
			local travel_t = (math.max(0, H.dist2d_xy(sx, sy, lx, ly)) / e_spec.pull_speed) + e_spec.cast_point + ping
			if rem <= (travel_t + 0.08) and rem >= math.max(0.08, travel_t - 0.12) then
				if H.place_stone(me, sx, sy, lz or 0, now, reserve, false) then
					H.order_cast_pos(me, e, sx, sy, lz or 0, true)
					if spot_rec then
						spot_rec.fired = true
						spot_rec.fired_by = "e"
					end
					state.util.cast_lock_until = now + e_spec.cast_point + ping + 0.08
					state.util.next_order_at = now + 0.08
					u.landing_hero, u.landing_at = ent, now + rem
					H.trace("timed_e", ent and NPC.GetUnitName(ent) or "spot", "CAST", "landing", now)
					return true
				end
			end
		end
	end
	return false
end

function H.tick_timed_stasis(me, now)
	if not cfg.timed_stasis or not me or not now or H.is_silenced(me) or Input.IsInputCaptured() then
		return false
	end
	local my_team = Entity.GetTeamNum(me)
	local low_hp_self = (H.get_hp_pct(me) < 0.30)
	local heroes = H.heroes()
	for i = 1, #heroes do
		local e = heroes[i]
		if H.is_valid_enemy_hero(e, my_team) then
			local ex, ey, ez = H.get_xyz(e)
			if ex then
				local is_st, st_rem = H.is_in_static_stasis(e, now)
				local is_pet_only = NPC and type(NPC.HasModifier) == "function" and H.is_petrified(e) == true
				if is_st and (not is_pet_only) and (not low_hp_self) and H.try_fire_timed_landing(me, ex, ey, ez, st_rem, e, nil, now) then
					return true
				end
				if (not low_hp_self) and NPC and type(NPC.HasModifier) == "function" and NPC.HasModifier(e, K.MOD_AEGIS_REINC) == true then
					local mod = NPC.GetModifier(e, K.MOD_AEGIS_REINC)
					local die = (mod and Modifier and type(Modifier.GetDieTime) == "function") and Modifier.GetDieTime(mod) or 0
					if type(die) == "number" and die > now then
						if H.try_fire_timed_landing(me, ex, ey, ez, die - now, e, nil, now) then
							return true
						end
					end
				end
			end
		end
	end
	if low_hp_self then
		return false
	end
	for pass = 1, 2 do
		local spots = pass == 1 and state.util.aegis_spots or state.util.tp_spots
		for idx, rec in pairs(spots) do
			local hero = rec.hero
			if now > (rec.timeout or rec.end_at or 0) + 0.5 or rec.ambiguous
				or (hero and (not Entity.IsEntity(hero) or Entity.GetTeamNum(hero) == my_team)) then
				spots[idx] = nil
			elseif not rec.fired and not rec.cancelled and rec.pos and hero and Entity.IsHero(hero)
				and not Entity.IsDormant(hero) and not NPC.IsIllusion(hero)
				and (pass == 1 or H.is_valid_enemy_hero(hero, my_team))
				and not (state.orders.cancelled and rec.created_at and rec.created_at <= (state.orders.cancelled_at or 0)) then
				local die = H.observed_end(hero, pass == 1 and K.MOD_AEGIS_REINC or K.MOD_TP)
				if die and die > now and not H.get_unit_cc_rem(hero, now).is_bkb then
					rec.end_at = die
					if H.try_fire_timed_landing(me, rec.pos.x, rec.pos.y, rec.pos.z, die - now, hero, rec, now) then return true end
				end
			end
		end
	end
	return false
end

function H.tick_utilities(me, now, move_only)
	if not me or not now or Input.IsInputCaptured() then
		return false
	end
	H.ensure_es_abilities(me)
	if H.is_stunned_or_hexed(me) or H.is_self_channelling(me) or H.is_rolling(me) then
		return false
	end
	if state.roll.watching or H.is_ab_in_phase(state.ab.q) or H.is_ab_in_phase(state.ab.w) or H.is_ab_in_phase(state.ab.e) or H.is_ab_in_phase(state.ab.r) or H.is_ab_in_phase(state.ab.f) then
		return false
	end
	if now < H.max_cast_lock_until() or now < state.util.next_order_at then
		return false
	end
	if H.tick_auto_interrupt(me, now, move_only) then
		return true
	end
	return not move_only and H.tick_timed_stasis(me, now)
end

function H.tick_manual_assist(me, now)
	if not me or not now or not cfg.manual_assist then
		return
	end
	H.ensure_es_abilities(me)
end

function H.panel_style()
	local v = cfg.hud_style
	if type(v) ~= "number" or v < 0 or v > 3 then
		return 1
	end
	return math.floor(v)
end

function H.panel_lerp_col(c1, c2, t, alpha_mul)
	local k = H.clamp(t or 0, 0, 1)
	local am = H.clamp(alpha_mul or 1, 0, 1)
	local r1 = (c1 and c1.r) or 255
	local g1 = (c1 and c1.g) or 255
	local b1 = (c1 and c1.b) or 255
	local a1 = (c1 and c1.a) or 255
	local r2 = (c2 and c2.r) or 255
	local g2 = (c2 and c2.g) or 255
	local b2 = (c2 and c2.b) or 255
	local a2 = (c2 and c2.a) or 255
	local r = math.floor(r1 + (r2 - r1) * k + 0.5)
	local g = math.floor(g1 + (g2 - g1) * k + 0.5)
	local b = math.floor(b1 + (b2 - b1) * k + 0.5)
	local a = math.floor((a1 + (a2 - a1) * k) * am + 0.5)
	return Color(r, g, b, H.clamp(a, 0, 255))
end

function H.panel_orb_colors(t, alpha)
	local p = (t or 0) * 1.35
	local c_jade = R.orb_c1
	local c_cyan = R.orb_c2
	local c_gold = R.orb_c3
	if not c_jade then
		c_jade = Color(76, 226, 152, 240)
		c_cyan = Color(64, 198, 224, 240)
		c_gold = Color(238, 192, 74, 240)
		R.orb_c1 = c_jade
		R.orb_c2 = c_cyan
		R.orb_c3 = c_gold
	end
	local function sample(ph)
		local m = ph % 3
		if m < 1 then
			return H.panel_lerp_col(c_jade, c_cyan, m, alpha)
		elseif m < 2 then
			return H.panel_lerp_col(c_cyan, c_gold, m - 1, alpha)
		else
			return H.panel_lerp_col(c_gold, c_jade, m - 2, alpha)
		end
	end
	return sample(p), sample(p + 0.85), sample(p + 1.70), sample(p + 2.45)
end

function H.panel_fill(x, y, w, h, color, radius)
	local ix = math.floor(x + 0.5)
	local iy = math.floor(y + 0.5)
	local iw = math.max(1, math.floor(w + 0.5))
	local ih = math.max(1, math.floor(h + 0.5))
	Render.FilledRect(Vec2(ix, iy), Vec2(ix + iw, iy + ih), color, radius or 0, Enum.DrawFlags.RoundCornersAll)
end

function H.panel_frame(x, y, w, h, theme, color, radius, alpha, frameless, no_blur)
	local ix = math.floor(x + 0.5)
	local iy = math.floor(y + 0.5)
	local iw = math.max(2, math.floor(w + 0.5))
	local ih = math.max(2, math.floor(h + 0.5))
	local rad = radius or 0
	local al = H.clamp(alpha or 1, 0, 1)
	local st = H.panel_style()
	local a = Vec2(ix, iy)
	local b = Vec2(ix + iw, iy + ih)
	local o1, o2, o3, o4 = nil, nil, nil, nil
	if st == 3 then
		o1, o2, o3, o4 = H.panel_orb_colors(R.panel_time, al * 0.88)
	end
	if st >= 1 and al >= 0.08 and iw >= 6 and ih >= 6 and type(Render.Shadow) == "function" then
		if st == 1 then
			Render.Shadow(a, b, Color(0, 0, 0, math.floor(105 * al + 0.5)), 12, rad, Enum.DrawFlags.ShadowCutOutShapeBackground, Vec2(0, 2))
		elseif st == 2 then
			Render.Shadow(a, b, H.panel_alpha(theme.primary, 0.40 * al), 16, rad, Enum.DrawFlags.ShadowCutOutShapeBackground, Vec2(0, 0))
		elseif st == 3 then
			Render.Shadow(a, b, H.panel_alpha(o1, 0.43), 18, rad, Enum.DrawFlags.ShadowCutOutShapeBackground, Vec2(0, 0))
		end
	end
	if st >= 1 and (not no_blur) and al >= 0.08 and iw >= 6 and ih >= 6 and (R.panel_blur_strength or 0) > 0.02 and ((color and color.a) or 255) < 255 and type(Render.Blur) == "function" then
		Render.Blur(a, b, R.panel_blur_strength, al, rad, Enum.DrawFlags.RoundCornersAll)
	end
	Render.FilledRect(a, b, H.panel_alpha(color, al), rad, Enum.DrawFlags.RoundCornersAll)
	if st >= 1 and iw > (rad * 2 + 8) and al >= 0.15 and type(Render.Gradient) == "function" then
		local sheen = math.floor(18 * al + 0.5)
		Render.Gradient(Vec2(ix + rad, iy + 1), Vec2(ix + iw - rad, iy + 2), Color(255, 255, 255, 0), Color(255, 255, 255, sheen), Color(255, 255, 255, 0), Color(255, 255, 255, sheen))
	end
	if st == 2 and type(Render.OutlineGradient) == "function" then
		local pulse = 0.48 + 0.34 * math.sin((R.panel_time or 0) * 2.4)
		local c_pri = H.panel_alpha(theme.primary, pulse * al)
		local c_out = H.panel_alpha(theme.outline, al)
		Render.OutlineGradient(a, b, c_pri, c_out, c_out, c_pri, rad, Enum.DrawFlags.RoundCornersAll, 1.2)
	elseif st == 3 and type(Render.OutlineGradient) == "function" then
		Render.OutlineGradient(a, b, o1, o2, o4, o3, rad, Enum.DrawFlags.RoundCornersAll, 1.35)
	elseif not frameless then
		Render.Rect(a, b, H.panel_alpha(theme.outline, al), rad, Enum.DrawFlags.RoundCornersAll, 1)
	end
end

function H.ctrl_held()
	if not Input or type(Input.IsKeyDown) ~= "function" then
		return false
	end
	local bc = Enum and Enum.ButtonCode
	if not bc then
		return false
	end
	local lc = (bc.KEY_LCONTROL ~= nil) and Input.IsKeyDown(bc.KEY_LCONTROL, true) == true
	local rc = (bc.KEY_RCONTROL ~= nil) and Input.IsKeyDown(bc.KEY_RCONTROL, true) == true
	return lc or rc
end

function H.can_toggle_badge()
	return not cfg.inv_badge_ctrl or H.ctrl_held()
end

function H.can_drag_panel()
	return cfg.hud_drag_mode == 2 or (cfg.hud_drag_mode == 1 and H.ctrl_held())
end

function H.fit_text(font, sz, text, max_w)
	local s = tostring(text or "")
	if max_w <= 8 or s == "" then
		return ""
	end
	if H.text_size(font, sz, s).x <= max_w then
		return s
	end
	local lo = 1
	local hi = #s
	local best = ".."
	while lo <= hi do
		local mid = math.floor((lo + hi) * 0.5)
		local cut = mid
		while cut > 0 and cut < #s and s:byte(cut + 1) >= 128 and s:byte(cut + 1) < 192 do
			cut = cut - 1
		end
		local cand = s:sub(1, cut) .. ".."
		if H.text_size(font, sz, cand).x <= max_w then
			best = cand
			lo = mid + 1
		else
			hi = mid - 1
		end
	end
	return best
end

function H.key_code_name(code)
	if not code or code <= 0 then
		return nil
	end
	if not R.key_names then
		local map = {}
		local bc = Enum and Enum.ButtonCode
		if bc then
			local chars = "0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZ"
			for ci = 1, #chars do
				local ch = chars:sub(ci, ci)
				local kv = bc["KEY_" .. ch]
				if type(kv) == "number" and kv > 0 then
					map[kv] = ch
				end
			end
			for fi = 1, 24 do
				local fn = "F" .. tostring(fi)
				local kv = bc["KEY_" .. fn]
				if type(kv) == "number" and kv > 0 then
					map[kv] = fn
				end
			end
			for i = 0, 9 do
				local kv = bc["KEY_PAD_" .. i]
				if type(kv) == "number" and kv > 0 then
					map[kv] = "NUM" .. tostring(i)
				end
			end
			local custom = {
				{ bc.KEY_MOUSE1, "LMB" }, { bc.KEY_MOUSE2, "RMB" }, { bc.KEY_MOUSE3, "MMB" },
				{ bc.KEY_MOUSE4, "M4" }, { bc.KEY_MOUSE5, "M5" },
				{ bc.KEY_MWHEELUP, "MWU" }, { bc.KEY_MWHEELDOWN, "MWD" },
				{ bc.KEY_LCONTROL, "LCTRL" }, { bc.KEY_RCONTROL, "RCTRL" },
				{ bc.KEY_LSHIFT, "LSHFT" }, { bc.KEY_RSHIFT, "RSHFT" },
				{ bc.KEY_LALT, "LALT" }, { bc.KEY_RALT, "RALT" },
				{ bc.KEY_SPACE, "SPACE" }, { bc.KEY_TAB, "TAB" }, { bc.KEY_CAPSLOCK, "CAPS" },
				{ bc.KEY_BACKQUOTE, "~" }, { bc.KEY_MINUS, "MINUS" }, { bc.KEY_EQUAL, "=" },
				{ bc.KEY_LBRACKET, "[" }, { bc.KEY_RBRACKET, "]" },
				{ bc.KEY_COMMA, "," }, { bc.KEY_PERIOD, "." }, { bc.KEY_SLASH, "/" },
				{ bc.KEY_UP, "UP" }, { bc.KEY_DOWN, "DOWN" }, { bc.KEY_LEFT, "LEFT" }, { bc.KEY_RIGHT, "RIGHT" },
				{ bc.KEY_HOME, "HOME" }, { bc.KEY_END, "END" }, { bc.KEY_PAGEUP, "PGUP" }, { bc.KEY_PAGEDOWN, "PGDN" },
				{ bc.KEY_INSERT, "INS" }, { bc.KEY_DELETE, "DEL" }, { bc.KEY_BACKSPACE, "BACK" }, { bc.KEY_ENTER, "ENTER" },
				{ bc.KEY_PAD_PLUS, "NUM+" }, { bc.KEY_PAD_MINUS, "NUM-" }, { bc.KEY_PAD_DIVIDE, "NUM/" }, { bc.KEY_PAD_MULTIPLY, "NUM*" },
				{ bc.KEY_PAD_DECIMAL, "NUM." }, { bc.KEY_PAD_ENTER, "NUMENT" }, { bc.KEY_NUMLOCK, "NUM" }, { bc.KEY_ESCAPE, "ESC" },
			}
			for i = 1, #custom do
				if type(custom[i][1]) == "number" and custom[i][1] > 0 then
					map[custom[i][1]] = custom[i][2]
				end
			end
		end
		R.key_names = map
	end
	return R.key_names[code] or ("K" .. tostring(code))
end

function H.format_bind_keys(w)
	if not w or type(w.Buttons) ~= "function" then
		return nil
	end
	local b1, b2 = w:Buttons()
	local k1 = (b1 and b1 > 0) and H.key_code_name(b1) or nil
	local k2 = (b2 and b2 > 0) and H.key_code_name(b2) or nil
	if k1 and k2 and b1 ~= b2 then
		return k1 .. "+" .. k2
	end
	return k1 or k2
end

function H.has_shard(me)
	if not me or not NPC or type(NPC.HasModifier) ~= "function" then
		return false
	end
	return (NPC.HasShard and NPC.HasShard(me) == true) or NPC.HasModifier(me, "modifier_item_aghanims_shard") == true
end

function H.draw_world_ring(wx, wy, wz, radius, scr, col, thickness, dashed, label)
	if not radius or radius <= 10 or not R.ring_cos or not R.ring_sin then
		return
	end
	local cos_t = R.ring_cos
	local sin_t = R.ring_sin
	local sx = R.ring_sx
	local sy = R.ring_sy
	local vis_t = R.ring_vis
	local segs = #cos_t
	local ts = H.text_size(R.font_b, 11, label)
	local pad = math.ceil(ts.x * 0.5) + 10
	local anchor, score
	for i = 1, segs do
		local p, vis = Render.WorldToScreen(Vector(wx + cos_t[i] * radius, wy + sin_t[i] * radius, wz))
		if vis and p and p.x >= 0 and p.x <= scr.x and p.y >= 0 and p.y <= scr.y then
			sx[i] = math.floor(p.x + 0.5)
			sy[i] = math.floor(p.y + 0.5)
			vis_t[i] = true
			if p.x >= pad and p.x <= scr.x - pad and p.y >= 16 and p.y <= scr.y - 16 then
				local s = (dashed and -p.x or p.x) - p.y * 0.45
				if not score or s > score then anchor, score = i, s end
			end
		else
			vis_t[i] = false
		end
	end
	for i = 1, segs do
		local ni = (i < segs) and (i + 1) or 1
		if vis_t[i] and vis_t[ni] then
			local ex, ey = sx[ni], sy[ni]
			if dashed then
				ex = sx[i] + (ex - sx[i]) * 0.68
				ey = sy[i] + (ey - sy[i]) * 0.68
			end
			Render.Line(Vec2(sx[i], sy[i]), Vec2(ex, ey), col, thickness)
		end
	end
	if anchor then
		local x, y = sx[anchor], sy[anchor]
		H.panel_fill(x - pad + 4, y - 10, pad * 2 - 8, 20, Color(12, 19, 29, 232), 5)
		Render.Text(R.font_b, 11, label, Vec2(x - math.floor(ts.x * 0.5), y - math.floor(ts.y * 0.5)), Color(col.r, col.g, col.b, 255))
	end
end

function H.draw_e_range_rings(me, scr)
	local mode = cfg.e_range_mode or 0
	if mode == 0 or not cfg.draw_e_ranges or not me then return end
	local save = state.active_mode == "SAVE"
	local attack = state.active_mode == "COMBO" or state.active_mode == "TRADE"
	local stone = mode == 2 or mode == 3 or (mode == 1 and attack)
	local ally = mode == 2 or mode == 4 or (mode == 1 and save)
	if not stone and not ally then return end
	H.ensure_es_abilities(me)
	local e = state.ab.e
	if not e or not Ability or type(Ability.GetLevel) ~= "function" or (Ability.GetLevel(e) or 0) <= 0 then
		return
	end
	local mx, my, mz = H.get_xyz(me)
	if not mx then
		return
	end
	local e_spec = H.get_e_spec(me, e)
	if stone then
		local radius = e_spec.stone_range
		local label = L("esp_ring_stone") .. " · " .. tostring(math.floor(radius + 0.5))
		H.draw_world_ring(mx, my, mz, radius, scr, Color(255, 198, 102, attack and 218 or 158), attack and 2.1 or 1.6, true, label)
	end
	if ally then
		local radius = e_spec.ally_range
		local label = L(H.has_shard(me) and "esp_ring_ally_shard" or "esp_ring_ally") .. " · " .. tostring(math.floor(radius + 0.5))
		H.draw_world_ring(mx, my, mz, radius, scr, Color(110, 214, 255, save and 230 or 170), save and 2.1 or 1.6, false, label)
	end
end

function H.hud_bar_pos(unit)
	local x, y, z = H.get_xyz(unit)
	if not x then return nil end
	local hbo = type(NPC.GetHealthBarOffset) == "function" and NPC.GetHealthBarOffset(unit, true)
	if type(hbo) ~= "number" or hbo <= 0 then hbo = 190 end
	local p, visible = Render.WorldToScreen(Vector(x, y, z + hbo + 28))
	if visible then return p end
end

function H.hud_visible(unit)
	return unit and Entity.IsEntity(unit) and Entity.IsAlive(unit) and not Entity.IsDormant(unit)
end

function H.hud_fresh(rec, now, ttl)
	return rec and rec.at and now >= rec.at and now - rec.at <= ttl
end

function H.hud_name(unit)
	if not H.hud_visible(unit) then
		return nil
	end
	local raw = NPC.GetUnitName(unit) or ""
	if raw == "" then return nil end
	local names = R.hud_names
	if not names then
		names = {}
		R.hud_names = names
	end
	if not names[raw] then
		local clean = raw:gsub("^npc_dota_hero_", ""):gsub("^npc_dota_", ""):gsub("_", " ")
		names[raw] = clean:gsub("(%a)(%w*)", function(a, b) return a:upper() .. b end)
	end
	return names[raw]
end

function H.reset_hud_attempt()
	local hud = state.hud
	hud.attempt, hud.last, hud.inspect, hud.preview, hud.spread = nil, nil, nil, nil, nil
	hud.preview_at, hud.seq = nil, nil
end

function H.toggle_last_attempt()
	local hud = state.hud
	hud.inspect = not hud.inspect and cfg.enable and cfg.draw_enable and not hud.attempt
end

function H.hud_tick(me, now, mode)
	local hud = state.hud
	local a = hud.attempt
	if a and (a.actor ~= me or now < a.start) then
		H.reset_hud_attempt()
		a = nil
	end
	if a and mode ~= a.mode then
		a.finish = now
		a.after = H.get_stone_charges(me)
		hud.last, hud.attempt = a, nil
		a = nil
	end
	if mode then
		hud.inspect, hud.preview = nil, nil
		if not a then
			hud.spread = nil
			hud.seq = (hud.seq or 0) + 1
			a = { id = hud.seq, start = now, actor = me, mode = mode, before = H.get_stone_charges(me) }
			hud.attempt, hud.last = a, nil
		end
		a.at = now
	elseif cfg.hud_detail == 2 and cfg.draw_enable and not hud.inspect
		and Entity.IsAlive(me) and (not state.orders.cancelled or now - (state.orders.cancelled_at or now) >= 0.25)
		and not (Menu and Menu.Opened()) and not Input.IsInputCaptured() then
		if not hud.preview_at or now < hud.preview_at or now - hud.preview_at >= 0.06 then
			hud.preview_at, hud.preview = now, nil
			if cfg.draw_insec_arrow then H.preview_insec(me, now) end
			H.preview_peel(me, now)
		end
	else
		hud.preview = nil
	end
end

function H.hud_target(mode)
	local focus = state.combo.focus
	if focus and (mode == "COMBO" or (state.auto_action == mode and (mode == "TRADE" or mode == "INSEC"))) then
		if focus.hidden_at or focus.ended then return end
		if focus.target then return focus.target end
	end
	local pick = (mode == "SAVE" and state.save) or (mode == "TRADE" and state.trade)
		or (mode == "INSEC" and state.insec) or (mode == "COMBO" and state.combo)
	return pick and pick.target or nil
end

function H.draw_target_marker(me, scr, target)
	if not target or target == me then return end
	local ally = state.active_mode == "SAVE"
	local team = Entity.GetTeamNum(me)
	if ally then
		if not H.hud_visible(target) or not Entity.IsHero(target) or Entity.GetTeamNum(target) ~= team or NPC.IsIllusion(target) then return end
	elseif not H.is_valid_enemy_hero(target, team) then
		return
	end
	local p = H.hud_bar_pos(target)
	if not p or p.x < 14 or p.x > scr.x - 14 or p.y > scr.y - 4 then return end
	local x = math.floor(p.x + 0.5)
	local y = math.floor(p.y + 0.5) - 12
	if y < 14 then return end
	if not R.marker_edge then
		R.marker_edge = Color(16, 20, 29, 250)
		R.marker_gold, R.marker_blue = Color(255, 190, 43, 255), Color(80, 207, 255, 255)
		R.marker_glint = Color(255, 255, 241, 210)
	end
	local color = ally and R.marker_blue or R.marker_gold
	local left, tip, right = Vec2(x - 9, y - 7), Vec2(x, y), Vec2(x + 9, y - 7)
	Render.Line(left, tip, R.marker_edge, 7)
	Render.Line(right, tip, R.marker_edge, 7)
	Render.Line(left, tip, color, 4)
	Render.Line(right, tip, color, 4)
	local shine = Vec2(x, y - 1)
	Render.Line(Vec2(x - 8, y - 7), shine, R.marker_glint, 1)
	Render.Line(Vec2(x + 8, y - 7), shine, R.marker_glint, 1)
end

function H.hud_finish(me, now)
	local a = state.hud.attempt
	if not a or me ~= a.actor then return end
	local target = H.hud_target(a.mode)
	if a.target ~= target then
		a.target = target
		a.name = H.hud_name(target)
		if a.plan and a.plan.at ~= now then a.plan = nil end
		if a.hint and a.hint.at ~= now then a.hint = nil end
		if a.order and a.order.at ~= now then a.order = nil end
	end
	if a.mode == "TRADE" then a.wave = state.trade and state.trade.wave and not state.trade.done end
	if a.mode == "COMBO" or a.mode == "TRADE" then a.creep = state.creep_hint end
	a.after = H.get_stone_charges(me)
end

function H.hud_plan(kind, target, x, y, now, aux, number, label, is_aghs, stone_plan)
	local hud = state.hud
	local a = hud.attempt
	local k
	if not a and cfg.hud_detail == 2 and (kind == "INSEC" or (kind == "Q" and aux and label ~= "stone")) then
		k = "preview"
	elseif kind == "R" then
		k = "spread"
	elseif not a then
		return
	else
		k = "plan"
	end
	local owner = k == "plan" and a or hud
	local rec = owner[k] or {}
	owner[k] = rec
	rec.kind, rec.target, rec.x, rec.y, rec.at, rec.aux, rec.number = kind, target, x, y, now, aux, number
	rec.is_aghs = is_aghs == true
	rec.label = label or (kind == "INSEC" and state.insec.label) or nil
	rec.sx, rec.sy, rec.sz = H.get_xyz(kind == "W" and a.actor or target)
	if kind == "Q" and label == "stone" and stone_plan and x and y then
		rec.sx, rec.sy = stone_plan.stone_x, stone_plan.stone_y
		if not rec.sx or not rec.sy then owner[k] = nil return end
		local dx, dy = H.unit_dir(x - rec.sx, y - rec.sy)
		local reach = H.get_q_spec(a.actor, state.ab.q).rock_dist
		rec.x, rec.y = rec.sx + dx * reach, rec.sy + dy * reach
	elseif kind == "INSEC" and rec.sx and x and y then
		rec.distance = math.floor(H.dist2d_xy(rec.sx, rec.sy, x, y) + 0.5)
	end
	if a and kind == "W" then
		a.forecast = H.hud_name(aux or target)
	end
end

function H.hud_hint(key, reason, target, now, value)
	local a = state.hud.attempt
	if not a then return end
	local h = a.hint or {}
	a.hint = h
	h.key, h.reason, h.target, h.at, h.value = key, reason, target, now or a.at, value
	if key == "STOP" then
		a.stop, a.plan = h.at, nil
	elseif reason == "blocked" and a.plan and a.plan.kind == "W" and target then
		a.plan.aux = target
		a.forecast = H.hud_name(target)
	elseif reason == "interrupt" and a.order and a.order.key == key then
		a.order.target, a.order.name = target, H.hud_name(target)
	end
end

do
	local spells = { [K.AB_Q] = "Q", [K.AB_W] = "W", [K.AB_E] = "E", [K.AB_D] = "D", [K.AB_R] = "R", [K.AB_F] = "F" }
	function H.hud_order(me, ability, target, pos, now)
		local a = state.hud.attempt
		if not a or a.actor ~= me or not ability or not Entity.IsAbility(ability) then return end
		local raw = Ability.GetName(ability) or ""
		local key = spells[raw] or raw:gsub("^item_", ""):gsub("_", " ")
		local chosen = H.hud_target(a.mode)
		local order = { key = key, at = now or a.at, target = target, name = H.hud_name(target), selected = H.hud_name(chosen) }
		if key ~= "W" and key ~= "D" and a.plan and a.plan.kind == "W" then a.plan = nil end
		if key == "W" then
			order.roll_id = (state.roll.id or 0) + 1
			order.sx, order.sy, order.sz = H.get_xyz(me)
		end
		a.order, a.hint = order, nil
		if not a.first or (a.first.key == "D" and key ~= "D") or key == "W" then
			a.first, a.follow = order, nil
		elseif not a.follow and key ~= "D" then
			a.follow = order
		end
		if key == "W" then
			a.roll, a.contact, a.stop = order, nil, nil
			if pos and not H.hud_fresh(a.plan, order.at, 0.15) then
				H.hud_plan("W", chosen, pos.x, pos.y, order.at)
			end
		end
	end
end

function H.hud_contact(target, now)
	local a = state.hud.attempt or state.hud.last
	if not a or a.contact or not H.hud_fresh(a.roll, now, 2.5) or not H.hud_visible(target) then return end
	if state.roll.id and (state.roll.manual or state.roll.id ~= a.roll.roll_id) then return end
	local x, y, z = H.get_xyz(target)
	a.contact = { at = now, target = target, name = H.hud_name(target), x = x, y = y, z = z }
	if a.follow and a.follow.at < now then a.follow = nil end
	a.plan = nil
end

function H.hud_current_plan(now)
	if state.orders.cancelled and now - (state.orders.cancelled_at or now) < 0.25 then return nil end
	local hud = state.hud
	local a = hud.attempt
	local p = (a and a.plan) or (not a and cfg.hud_detail == 2 and hud.preview)
	if a and (not H.hud_fresh(a, now, 0.20) or a.mode ~= state.active_mode) then return nil end
	local waiting = a and p and p.kind == "INSEC" and state.insec.kidnap
	if not (waiting and waiting.target == p.target and now <= waiting.confirm_by)
		and not H.hud_fresh(p, now, p and p.kind == "W" and 0.65 or 0.18) then return nil end
	if p.target and not H.hud_visible(p.target) then return nil end
	if p.aux and not H.hud_visible(p.aux) then return nil end
	if a and p.kind == "INSEC" and p.target ~= a.target then return nil end
	return p
end

function H.resolve_insec_preview(me, now)
	local p = H.hud_current_plan(now)
	if not p or p.kind ~= "INSEC" or not p.target or not p.x or not p.y then return nil end
	return p.target, p.x, p.y, p.label, p.is_aghs, state.hud.attempt ~= nil, p.number, p.distance
end

function H.draw_insec_arrow(me, scr, theme, now)
	if not cfg.draw_insec_arrow or not me then
		return
	end
	local tgt, lx, ly, lbl, is_aghs, is_active, residual, distance = H.resolve_insec_preview(me, now)
	if not tgt then
		return
	end
	local tx, ty, tz = H.get_xyz(tgt)
	if not tx then
		return
	end
	local p0, vis0 = Render.WorldToScreen(Vector(tx, ty, tz))
	local p1, vis1 = Render.WorldToScreen(Vector(lx, ly, tz))
	if not vis0 or not vis1 or not p0 or not p1 then
		return
	end
	if p0.x < -scr.x or p0.x > scr.x * 2 or p0.y < -scr.y or p0.y > scr.y * 2 then
		return
	end
	if p1.x < -scr.x or p1.x > scr.x * 2 or p1.y < -scr.y or p1.y > scr.y * 2 then
		return
	end
	local al = is_active and 0.94 or 0.68
	local col = is_aghs and Color(246, 200, 82, math.floor(255 * al + 0.5)) or H.panel_alpha(theme.primary, al)
	local s0 = Vec2(math.floor(p0.x + 0.5), math.floor(p0.y + 0.5))
	local s1 = Vec2(math.floor(p1.x + 0.5), math.floor(p1.y + 0.5))
	local dx = s1.x - s0.x
	local dy = s1.y - s0.y
	local len = math.sqrt(dx * dx + dy * dy)
	Render.Line(s0, s1, col, is_active and 3.0 or 2.2)
	if vis1 and len >= 4 and type(Render.FilledTriangle) == "function" then
		local ux = dx / len
		local uy = dy / len
		local head_l = is_active and 14 or 11
		local head_w = is_active and 7 or 5.5
		local bx = s1.x - ux * head_l
		local by = s1.y - uy * head_l
		local left = Vec2(math.floor(bx - uy * head_w + 0.5), math.floor(by + ux * head_w + 0.5))
		local right = Vec2(math.floor(bx + uy * head_w + 0.5), math.floor(by - ux * head_w + 0.5))
		Render.FilledTriangle({ s1, left, right }, col)
	end
	if vis1 then
		Render.Circle(s1, is_active and 12 or 9, col, 2.0, 0, 1.0, false, 20)
		Render.FilledCircle(s1, 3.5, col, 0, 1.0, 12)
	end
	if vis1 and s1.x >= 10 and s1.x <= (scr.x - 10) and s1.y >= 10 and s1.y <= (scr.y - 10) then
		local lkey = "esp_vis_fountain"
		if lbl == "tower" then
			lkey = "esp_vis_tower"
		elseif lbl == "ally" then
			lkey = "esp_vis_ally"
		elseif lbl == "cursor" then
			lkey = "esp_vis_cursor"
		end
		local txt = L(lkey)
		if lbl == "ally" and type(residual) == "number" then
			txt = txt .. " " .. tostring(math.floor(residual + 0.5))
		end
		if is_aghs then
			txt = txt .. " | " .. L("esp_hud_aghs") .. " " .. tostring(distance or "?")
		end
		txt = txt .. " ?"
		local tsz = H.text_size(R.font_b, 10, txt)
		local pw = math.ceil(tsz.x) + 12
		local ph = 18
		local px = math.floor(H.clamp(s1.x - pw * 0.5, 6, scr.x - pw - 6) + 0.5)
		local py = math.floor(H.clamp(s1.y + 14, 6, scr.y - ph - 6) + 0.5)
		H.panel_frame(px, py, pw, ph, theme, theme.main_background, 4, al, false, true)
		Render.Text(R.font_b, 10, txt, Vec2(px + 6, py + math.floor((ph - tsz.y) * 0.5)), col)
	end
end

function H.hud_status(now)
	local a = state.hud.attempt
	if (not state.active_mode and state.auto_blocked and ui.combo_key:IsDown())
		or (state.auto_action == "SAVE" and state.auto_target and not H.hud_visible(state.auto_target)) then
		return L("esp_save_repress"), nil, -1
	end
	local learn = cfg.hud_detail == 2
	if not a and not state.active_mode and cfg.save_auto and state.is_hero_active then
		local fx, shield = state.save.effect, state.save.shield
		if fx and fx.used and H.hud_fresh(fx, now, 0.70) and H.hud_visible(fx.target) then
			return L("esp_hud_grip"), H.hud_name(fx.target), 1
		end
		if shield and shield.seen and H.hud_fresh(shield, now, 1.10) and H.hud_visible(shield.target) then
			return L("esp_hud_statue"), H.hud_name(shield.target), 1
		end
	end
	if not a or not H.hud_fresh(a, now, 0.20) or a.mode ~= state.active_mode then
		local last = state.hud.last
		if not a and last and H.hud_fresh(last.contact, now, 0.65) then
			return L("esp_hud_hit"), last.contact.name, 1
		end
		local passive = not a and learn and H.hud_current_plan(now)
		if passive and passive.kind == "Q" and passive.aux then
			return L("esp_hud_peel"), H.hud_name(passive.target)
		end
		if not a and not state.active_mode and not H.format_bind_keys(ui.combo_key) then return L("esp_hud_bind") end
		return nil
	end
	local h = a.hint
	local p = H.hud_current_plan(now)
	local o = a.order
	local target = H.hud_visible(a.target) and a.name or nil
	if H.hud_fresh(h, now, 0.28) and (not h.target or H.hud_visible(h.target)) then
		local reason = h.reason
		local name = h.target ~= a.actor and H.hud_name(h.target) or nil
		if h.key == "STOP" then return L("esp_hud_stop"), nil, -1 end
		if reason == "cooldown" then return string.format(L("esp_hud_cd"), h.key, h.value or 0), nil, -1 end
		if reason == "target_hidden" then return L("esp_hud_hidden"), nil, 0 end
		if reason == "target_lost" then return L("esp_hud_lost"), nil, -1 end
		if reason == "wait_entry" then return L("esp_hud_entry"), name, 0 end
		if reason == "wait_chain_cc" then return L("esp_hud_chain"), name, 0 end
		if reason == "blink_close" then return L("esp_hud_blink"), name, 0 end
		if reason == "attack_first" then return L("esp_hud_hit_first"), name, 1 end
		if reason == "finish" then return L("esp_hud_finish_w"), name, 1 end
		if reason == "protect_ally" then return L("esp_hud_peel_w"), name, 1 end
		if reason == "chain_control" then return L("esp_hud_link_w"), name, 1 end
		if reason == "chase" then return L("esp_hud_chase_w"), name, 1 end
		if reason == "channel_late" then return L("esp_hud_late"), name, -1 end
		if reason == "zone" then return L("esp_hud_zone"), name, -1 end
		if reason == "bkb" then return L("esp_hud_immune"), name, -1 end
		if reason == "save_f_off" then return L("esp_hud_f_off"), name, -1 end
		if reason == "save_no_aghs" then return L("esp_hud_f_aghs"), name, -1 end
		if reason == "save_channel" then return L("esp_hud_f_channel"), name, -1 end
		if reason == "save_silence" then return L("esp_hud_f_silence"), name, -1 end
		if reason == "save_invuln" then return L("esp_hud_f_invuln"), name, -1 end
		if reason == "save_wait" then return L("esp_hud_wait_f"), name, -1 end
		if reason == "save_stone" then return L("esp_hud_cast_f"), name, 1 end
		if reason == "save_keep" then
			if state.save.preserve and state.save.preserve[h.target] and state.save.preserve[h.target].seen then
				return L("esp_hud_statue"), name, 1
			end
			return L("esp_hud_keep_f"), name, 0
		end
		if reason == "save_unsafe" then return L("esp_hud_bad_spot"), name, -1 end
		if reason == "blocked" then return L("esp_hud_blocked"), name, -1 end
		if reason == "locked" then return L("esp_hud_locked"), name, -1 end
		if reason == "save_range" then return string.format(L("esp_save_range"), h.value or 0), name, -1 end
		if reason == "no_save_spell" then return L("esp_save_wait"), name, -1 end
		if reason == "align_q" then return L("esp_save_angle"), name, 0 end
		if reason == "duel_over" then return L("esp_save_done"), name, 0 end
		if reason == "kick_blocked" then return L("esp_save_block"), name, -1 end
		if reason == "mana" then return h.key .. " · " .. L("esp_hud_mana"), name, -1 end
		if reason == "miss" then return L("esp_hud_miss"), name, -1 end
		if reason == "risk" then return L("esp_hud_risk"), name, -1 end
		if reason == "interrupt" then return L("esp_hud_sent") .. " E", name, 1 end
	end
	if a.mode == "SAVE" and target then
		local fx, shield = state.save.effect, state.save.shield
		if fx and fx.target == a.target and fx.used and H.hud_fresh(fx, now, 0.70) then return L("esp_hud_grip"), target, 1 end
		if shield and shield.target == a.target and shield.seen and now < shield.expires then return L("esp_hud_statue"), target, 1 end
	end
	if p and p.kind == "SAVE" and (p.number or 0) > 0 then
		return string.format(L("esp_hud_range"), math.ceil(p.number)), H.hud_name(p.target), -1
	end
	if H.hud_fresh(a.contact, now, 0.48) then return L("esp_hud_hit"), a.contact.name, 1 end
	if H.hud_fresh(o, now, 0.32) then
		local name = o.target and H.hud_name(o.target) or nil
		local spread = state.hud.spread
		if o.key == "R" and spread and spread.at == o.at and spread.number and H.hud_visible(spread.target) then
			return L("esp_hud_sent") .. " · " .. string.format(L("esp_hud_near"), spread.number), nil, 1
		end
		if a.mode == "TRADE" and o.key == "Q" then return L("esp_hud_trade_q"), name or target, 1 end
		return L("esp_hud_sent") .. " " .. o.key, name or (not o.target and target), 1
	end
	if H.hud_fresh(a.roll, now, 1.8) and not a.contact then
		if a.stop then return L("esp_hud_stop"), nil, -1 end
		if p and p.kind == "W" and p.aux then return L("esp_hud_blocked"), H.hud_name(p.aux), -1 end
		return L("esp_hud_uncertain"), target
	end
	if learn then
		if H.hud_fresh(h, now, 0.12) and h.reason == "channel" and H.hud_visible(h.target) then
			return "E · " .. L("esp_hud_channel") .. " ?", H.hud_name(h.target)
		end
		if a.mode == "TRADE" and a.wave then return L("esp_hud_wave") end
		if p and p.kind == "Q" and p.aux and a.mode == "SAVE" then return L("esp_hud_peel"), H.hud_name(p.target) end
		if p and p.kind == "W" and p.aux then return L("esp_hud_blocked"), H.hud_name(p.aux), -1 end
		if p and p.kind == "W" then return "W ?", target end
		if p and p.kind == "INSEC" then return "Q ?", target end
	end
	if a.mode == "ESCAPE" then return L("esp_kb_escape") end
	if target and state.combo.focus and state.combo.focus.target == a.target then return L("esp_hud_focus"), target, 1 end
	if target then return L("esp_hud_target"), target end
	return a.mode == "SAVE" and L("esp_hud_ally") or L("esp_hud_enemy")
end

function H.draw_hud_status(x, y, w, h, theme, action, name, status)
	local c = R.status_text
	if not c or c.action ~= action or c.name ~= name or c.width ~= w or c.font ~= R.font_b then
		local label = H.fit_text(R.font_b, 11, action, w - 12)
		if name then
			local room = w - 12 - H.text_size(R.font_b, 11, label .. " · ").x
			if room >= 25 then label = H.fit_text(R.font_b, 11, name, room) .. " · " .. label end
		end
		c = { action = action, name = name, width = w, font = R.font_b, text = label, size = H.text_size(R.font_b, 11, label) }
		R.status_text = c
	end
	local col = status == -1 and theme.indication_inactive or theme.primary
	H.panel_fill(x, y, w, h, H.panel_alpha(col, status and 0.16 or 0.075), 4)
	H.panel_fill(x + 2, y + 3, 3, h - 6, status and col or theme.outline, 1)
	Render.Text(R.font_b, 11, c.text, Vec2(x + 9, math.floor(y + (h - c.size.y) * 0.5)), theme.active_widgets_text)
end

function H.hud_project(scr, x, y, z)
	if not x or not y then return nil end
	local p, vis = Render.WorldToScreen(Vector(x, y, z or 0))
	if vis and p and p.x >= 6 and p.y >= 6 and p.x <= scr.x - 6 and p.y <= scr.y - 6 then return p end
end

function H.draw_hud_tag(scr, theme, p, title, col)
	local sz = H.text_size(R.font_b, 11, title)
	local w = sz.x + 12
	local x = math.floor(H.clamp(p.x - w * 0.5, 4, scr.x - w - 4))
	local y = math.floor(p.y + 13)
	if y + 22 > scr.y then y = math.floor(p.y - 32) end
	H.panel_fill(x, y, w, 18, H.panel_alpha(theme.main_background, 0.96), 4)
	H.panel_fill(x + 1, y + 3, 2, 12, col, 1)
	Render.Text(R.font_b, 11, title, Vec2(x + 6, y + math.floor((18 - sz.y) * 0.5)), theme.active_widgets_text)
end

function H.draw_hud_training(scr, theme, now)
	if cfg.hud_detail ~= 2 or state.hud.inspect then return end
	if state.orders.cancelled and now - (state.orders.cancelled_at or now) < 0.25 then return end
	local a = state.hud.attempt
	local episode = a or state.hud.last
	local contact = episode and episode.contact
	if H.hud_fresh(contact, now, 0.42) and H.hud_visible(contact.target) then
		local p = H.hud_project(scr, contact.x, contact.y, contact.z)
		if p then
			local roll = episode.roll
			local from = roll and H.hud_project(scr, roll.sx, roll.sy, roll.sz)
			if from then Render.Line(from, p, theme.indication_active, 2) end
			Render.FilledCircle(p, 5, theme.indication_active, 0, 1.0, 12)
			H.draw_hud_tag(scr, theme, p, L("esp_hud_hit") .. " · " .. (contact.name or "?"), theme.indication_active)
		end
		return
	end
	local plan = H.hud_current_plan(now)
	if plan and plan.kind == "INSEC" then return end
	local accent = theme.primary
	if not plan or not plan.x or not plan.y then
		local r = state.hud.spread
		if H.hud_fresh(r, now, 0.25) and (r.number or 0) > 0 and H.hud_visible(r.target) then
			local p = H.hud_project(scr, r.x, r.y, r.sz)
			if p then
				Render.Circle(p, 6, accent, 2, 0, 1.0, false, 4)
				H.draw_hud_tag(scr, theme, p, "R · +" .. tostring(r.number) .. " ?", accent)
			end
			return
		end
		local c = a and a.creep
		if a and (a.mode == "COMBO" or a.mode == "TRADE") and cfg.creep_hint and H.hud_fresh(c, now, 0.3) and a.target == c.target
			and H.hud_visible(c.ent) and H.hud_visible(c.target) and not H.hud_fresh(a.order, now, 0.3) then
			local p = H.hud_project(scr, H.get_xyz(c.ent))
			if p then H.draw_hud_tag(scr, theme, p, L("esp_hud_creep"), accent) end
		end
		return
	end
	if plan.kind == "SAVE" and (plan.number or 0) > 0 then return end
	local from = H.hud_project(scr, plan.sx, plan.sy, plan.sz)
	local dest = H.hud_project(scr, plan.x, plan.y, plan.sz)
	if not from or not dest then return end
	local is_roll = plan.kind == "W"
	local first = is_roll and plan.aux and H.hud_project(scr, H.get_xyz(plan.aux))
	if is_roll and plan.aux and not first then return end
	Render.Line(from, first or dest, accent, 2)
	Render.Circle(dest, 6, accent, 2, 0, 1.0, false, is_roll and 20 or 4)
	if first then
		local red = theme.indication_inactive
		local dx, dy = dest.x - first.x, dest.y - first.y
		local steps = H.clamp(math.floor(math.sqrt(dx * dx + dy * dy) / 14), 1, 24)
		for i = 0, steps - 1 do
			local t, u = i / steps, (i + 0.42) / steps
			Render.Line(Vec2(first.x + dx*t, first.y + dy*t), Vec2(first.x + dx*u, first.y + dy*u), H.panel_alpha(accent, 0.5), 1.5)
		end
		Render.Line(Vec2(first.x - 5, first.y - 5), Vec2(first.x + 5, first.y + 5), red, 2)
		Render.Line(Vec2(first.x - 5, first.y + 5), Vec2(first.x + 5, first.y - 5), red, 2)
		H.draw_hud_tag(scr, theme, first, "W · " .. (H.hud_name(plan.aux) or "?") .. " ?", red)
	else
		if not is_roll then Render.Circle(from, 8, accent, 2, 0, 1.0, false, 16) end
		local label = plan.kind == "SAVE" and L("esp_kb_save") or plan.kind
		local peel = plan.kind == "Q" and plan.aux and plan.label ~= "stone"
		H.draw_hud_tag(scr, theme, dest, peel and L("esp_hud_peel") or (label .. " ?"), accent)
	end
end

function H.draw_last_attempt(me, scr, theme)
	local hud = state.hud
	if not hud.inspect or hud.attempt or state.active_mode then return end
	local a = hud.last
	if a and a.actor ~= me then return end
	local rows = {}
	if a then
		local first = a.first
		local mode = L("esp_kb_" .. string.lower(a.mode))
		rows[1] = {L("esp_hud_chosen"), (first and first.selected) or a.name or "?"}
		rows[2] = {L("esp_hud_order"), first and first.key or L("esp_hud_none")}
		if first and first.name then rows[#rows+1] = {L("esp_hud_recipient"), first.name} end
		if a.roll then
			rows[#rows+1] = {L("esp_hud_prediction"), a.forecast or "?"}
			rows[#rows+1] = {L("esp_hud_contact"), a.contact and a.contact.name or L("esp_hud_unknown")}
		end
		if a.stop then rows[#rows+1] = {"STOP", L("esp_hud_sent")} end
		rows[#rows+1] = {L("esp_hud_charges"), tostring(a.before) .. " > " .. tostring(a.after)}
		rows[#rows+1] = {L("esp_hud_follow"), a.follow and a.follow.key or L("esp_hud_none")}
		rows.title = mode .. "  #" .. tostring(a.id)
	else
		rows[1] = {L("esp_hud_empty"), ""}
		rows.title = ""
	end
	local w, h = math.min(324, scr.x - 12), 38 + 22 * #rows
	local x = math.floor((scr.x - w) * 0.5)
	local y = math.floor(H.clamp(scr.y * 0.16, 6, scr.y - h - 6))
	H.panel_frame(x, y, w, h, theme, theme.main_background, 7, 0.97, false, false)
	for i = 0, #rows do
		local label = i == 0 and L("esp_hud_last") or rows[i][1]
		local value = i == 0 and rows.title or rows[i][2]
		local cy = y + 9 + i * 22
		local font = i == 0 and R.font_b or R.font_n
		local text = H.fit_text(font, 12, label, value == "" and w - 20 or w * 0.56)
		local space = w - 28 - H.text_size(font, 12, text).x
		value = H.fit_text(R.font_b, 12, value, space)
		local sx = H.text_size(R.font_b, 12, value).x
		if i % 2 == 1 then H.panel_fill(x + 5, cy - 3, w - 10, 21, H.panel_alpha(theme.primary, 0.075), 4) end
		Render.Text(font, 12, text, Vec2(x + 10, cy), i == 0 and theme.primary or theme.primary_widgets_text)
		Render.Text(R.font_b, 12, value, Vec2(x + w - sx - 10, cy), theme.active_widgets_text)
	end
end

function H.draw_stone_header(me, theme, px, py, w, h, pad)
	local charges = H.get_stone_charges(me)
	local reserve = H.offense_reserve()
	local low = charges > 0 and charges <= reserve
	local text = string.format(L("esp_kb_stones"), charges)
	if low then text = text .. " · " .. L("esp_kb_reserve") end
	local font = R.font_b
	local size = 11
	local ts = H.text_size(font, size, text)
	local inner = w - 2*pad
	if ts.x + 30 > inner then
		size = 10
		ts = H.text_size(font, size, text)
	end
	local width = math.ceil(ts.x) + 12
	local room = inner - width - 5
	local title = L("esp_kb_hdr")
	if H.text_size(font, 12, title).x > room then title = L("esp_kb_short") end
	title = H.fit_text(font, 12, title, room)
	if title ~= "" then
		local title_sz = H.text_size(font, 12, title)
		Render.Text(font, 12, title, Vec2(px + pad, py + math.floor((h - title_sz.y) * 0.5 + 0.5)), theme.active_widgets_text)
	end
	local x, y = px + w - pad - width, py + math.floor((h - 18) * 0.5)
	local color
	if charges == 0 then
		color = Color(255, 116, 113, 255)
	elseif low then
		color = Color(255, 200, 85, 255)
	else
		color = Color(238, 242, 249, 255)
	end
	H.panel_fill(x, y, width, 18, Color(23, 30, 42, 250), 4)
	Render.Rect(Vec2(x, y), Vec2(x + width, y + 18), H.panel_alpha(color, (low or charges == 0) and 0.62 or 0.24), 4, Enum.DrawFlags.RoundCornersAll, 1)
	Render.Text(font, size, text, Vec2(x + 6, y + math.floor((18 - ts.y) * 0.5)), color)
end

function H.end_panel_drag()
	local hud = state.hud
	if not hud.kb_drag then return end
	if hud.kb_x ~= nil and hud.kb_y ~= nil then
		H.upd_kv_set("hud_kb_x", tostring(math.floor(hud.kb_x + 0.5)))
		H.upd_kv_set("hud_kb_y", tostring(math.floor(hud.kb_y + 0.5)))
	end
	hud.kb_drag = nil
end

function H.draw_keybinds_panel(me, scr, theme, now)
	local hud = state.hud
	if not cfg.draw_keybinds then
		H.end_panel_drag()
		hud.kb_rect = nil
		return
	end
	local pad = 7
	local hdr_h = 24
	local row_h = 21
	local row_gap = 3
	local icon_sz = 14
	local captured = Input and type(Input.IsInputCaptured) == "function" and Input.IsInputCaptured() == true

	local defs = R.hud_bind_defs
	if not defs then
		defs = {
			{ id = "combo", mode = "COMBO", icon = H.img(K.HERO_ICON), w = ui.combo_key },
			{ id = "insec", mode = "INSEC", icon = H.img(K.ICON_Q), w = ui.insec_key },
			{ id = "save", mode = "SAVE", icon = H.img(K.ICON_E), w = ui.save_key },
			{ id = "escape", mode = "ESCAPE", icon = H.img(K.ICON_W), w = ui.escape_key },
			{ id = "trade", mode = "TRADE", icon = H.img(K.ICON_Q), w = ui.trade_key },
		}
		R.hud_bind_defs, R.hud_rows = defs, {}
	end
	local two_keys = cfg.two_keys ~= false
	local auto = two_keys and state.auto_action == state.active_mode and state.auto_action
	if auto ~= "SAVE" and auto ~= "INSEC" and auto ~= "TRADE" then auto = nil end
	local active = auto and "COMBO" or state.active_mode
	local rows, n = R.hud_rows, 0
	for i = 1, #defs do
		local r = defs[i]
		r.bind = H.format_bind_keys(r.w)
		if r.bind then
			n = n + 1
			rows[n] = r
		else
			r.active, r.pressed, r.anim = false, false, 0
			R.kb_anim[r.id] = 0
		end
	end
	for i = #rows, n + 1, -1 do rows[i] = nil end
	local compact = (cfg.hud_detail or 0) > 0
	local lang = localization.GetLanguage()
	local dt_r = (R.panel_dt or 0.016) / 0.14
	local max_w = math.min(260, math.max(150, scr.x - 12))
	local req_w = 196
	for i = 1, n do
		local r = rows[i]
		local task = r.id == "combo" and auto or nil
		local keys = r.bind
		r.active = active == r.mode
		r.pressed = not captured and r.w:IsDown() == true
		if r.keys ~= keys or r.lang ~= lang or r.task ~= task then
			r.lang, r.keys, r.task, r.width = lang, keys, task, nil
			r.label = L("esp_kb_" .. r.id)
			if task then r.label = r.label .. " · " .. L("esp_kb_" .. string.lower(task)) end
			r.kw = math.max(30, math.min(82, math.ceil(H.text_size(R.font_b, 10, keys).x) + 12))
			r.k_shown = H.fit_text(R.font_b, 10, keys, r.kw - 4)
			r.kts = H.text_size(R.font_b, 10, r.k_shown)
			r.need = pad * 2 + 12 + icon_sz + 6 + math.ceil(H.text_size(R.font_n, 11, r.label).x) + 10 + r.kw
		end
		if r.need > req_w then req_w = r.need end
		local a = H.clamp((R.kb_anim[r.id] or 0) + (r.active and dt_r or -dt_r), 0, 1)
		R.kb_anim[r.id] = a
		r.anim = a * a * (3 - 2 * a)
	end
	local w = math.min(req_w, max_w)
	local action, name, status
	if compact then action, name, status = H.hud_status(now) end
	local base_h = hdr_h + 2 * pad + n * row_h + math.max(0, n - 1) * row_gap
	local gap = n > 0 and row_gap or 0
	local h = n == 0 and not action and hdr_h or base_h + (action and row_h + gap or 0)
	local max_h = compact and base_h + row_h + gap or h
	local limit_y = math.max(6, scr.y - max_h - 6)

	if hud.kb_x == nil or hud.kb_y == nil then
		local sx = tonumber(H.upd_kv_get("hud_kb_x", ""))
		local sy = tonumber(H.upd_kv_get("hud_kb_y", ""))
		hud.kb_x = sx or math.floor(scr.x * 0.015)
		hud.kb_y = sy or math.floor(scr.y * 0.56)
	end
	if hud.kb_drag then
		if H.hud_input_open() and H.can_drag_panel() and Input.IsKeyDown(Enum.ButtonCode.KEY_MOUSE1, true) then
			local mx, my = Input.GetCursorPos()
			hud.kb_x = H.clamp(mx - hud.kb_drag.ox, 6, math.max(6, scr.x - w - 6))
			hud.kb_y = H.clamp(my - hud.kb_drag.oy, 6, limit_y)
		else
			H.end_panel_drag()
		end
	end
	local px = math.floor(H.clamp(hud.kb_x, 6, math.max(6, scr.x - w - 6)) + 0.5)
	local py = math.floor(H.clamp(hud.kb_y, 6, limit_y) + 0.5)
	if not hud.kb_rect then
		hud.kb_rect = { x = px, y = py, w = w, h = h }
	else
		hud.kb_rect.x, hud.kb_rect.y, hud.kb_rect.w, hud.kb_rect.h = px, py, w, h
	end

	H.panel_frame(px, py, w, h, theme, theme.main_background, 7, 0.94, false, false)
	Render.FilledRect(Vec2(px, py), Vec2(px + w, py + hdr_h), theme.left_tabs_background, 7, Enum.DrawFlags.RoundCornersTop or Enum.DrawFlags.RoundCornersAll)

	H.draw_stone_header(me, theme, px, py, w, hdr_h, pad)

	local bg_off = H.panel_alpha(theme.input_text_bg, 0.64)
	local bg_on = H.panel_alpha(theme.primary, 0.22)
	local ind_off = H.panel_alpha(theme.outline, 0.80)
	local kbg_on = H.panel_alpha(theme.primary, 0.34)
	local cy = py + hdr_h + pad
	for i = 1, n do
		local r = rows[i]
		if i > 1 then
			cy = cy + row_gap
		end
		local rx = px + pad
		local rw = w - pad * 2
		local an = r.anim
		local bg = (an <= 0.001) and bg_off or ((an >= 0.999) and bg_on or H.panel_lerp_col(bg_off, bg_on, an, 1))
		local kbg = (an <= 0.001) and theme.button_background or ((an >= 0.999) and kbg_on or H.panel_lerp_col(theme.button_background, kbg_on, an, 1))
		local kbdr = (an <= 0.001) and theme.outline or ((an >= 0.999) and theme.primary or H.panel_lerp_col(theme.outline, theme.primary, an, 1))
		local tcol = (an <= 0.001) and theme.primary_widgets_text or ((an >= 0.999) and theme.active_widgets_text or H.panel_lerp_col(theme.primary_widgets_text, theme.active_widgets_text, an, 1))

		H.panel_fill(rx, cy, rw, row_h, bg, 4)
		if r.active and type(Render.FilledTriangle) == "function" then
			Render.FilledTriangle({Vec2(rx + 2, cy + 5), Vec2(rx + 8, cy + 10), Vec2(rx + 2, cy + 15)}, theme.primary)
		else
			H.panel_fill(rx + 2, cy + 3, 3, row_h - 6, ind_off, 1)
		end
		if r.pressed then kbdr = theme.primary end

		local kx = rx + rw - r.kw - 2
		local ky = cy + 2
		local kh = row_h - 4
		H.panel_fill(kx, ky, r.kw, kh, kbg, 4)
		Render.Rect(Vec2(kx, ky), Vec2(kx + r.kw, ky + kh), kbdr, 4, Enum.DrawFlags.RoundCornersAll, 1)
		local kts = r.kts
		Render.Text(R.font_b, 10, r.k_shown, Vec2(kx + math.floor((r.kw - kts.x) * 0.5 + 0.5), ky + math.floor((kh - kts.y) * 0.5 + 0.5)), tcol)

		local lx = rx + 9
		if r.icon then
			Render.Image(r.icon, Vec2(lx, cy + math.floor((row_h - icon_sz) * 0.5 + 0.5)), Vec2(icon_sz, icon_sz), Color(255, 255, 255, math.floor(195 + 60 * an)), 3, Enum.DrawFlags.RoundCornersAll, Vec2(0, 0), Vec2(1, 1), 0)
			lx = lx + icon_sz + 5
		end
		if r.width ~= w then
			r.width = w
			r.l_shown = H.fit_text(R.font_n, 11, r.label, kx - lx - 6)
			r.lts = H.text_size(R.font_n, 11, r.l_shown)
		end
		Render.Text(R.font_n, 11, r.l_shown, Vec2(lx, cy + math.floor((row_h - r.lts.y) * 0.5 + 0.5)), tcol)
		cy = cy + row_h
	end
	if action then H.draw_hud_status(px + pad, cy + gap, w - pad * 2, row_h, theme, action, name, status) end
end

function H.kb_panel_on_key(data)
	local hud = state.hud
	if not data or data.key ~= Enum.ButtonCode.KEY_MOUSE1 then
		return true
	end
	if data.event == Enum.EKeyEvent.EKeyEvent_KEY_UP then
		if hud.kb_drag then
			H.end_panel_drag()
			return false
		end
		return true
	end
	if data.event ~= Enum.EKeyEvent.EKeyEvent_KEY_DOWN then
		return true
	end
	local r = hud.kb_rect
	if not r or not state.is_hero_active or not cfg.draw_enable or not cfg.draw_keybinds then
		return true
	end
	if not H.can_drag_panel() or not H.hud_input_open() then return true end
	local mx, my = Input.GetCursorPos()
	if mx >= r.x and mx <= (r.x + r.w) and my >= r.y and my <= (r.y + r.h) then
		hud.kb_drag = { ox = mx - r.x, oy = my - r.y }
		return false
	end
	return true
end

function H.selected_hud_unit(me)
	if not me or not Entity.IsEntity(me) or NPC.GetUnitName(me) ~= K.HERO_NAME then return nil end
	if not Players or type(Players.GetLocal) ~= "function" or not Player or type(Player.GetSelectedUnits) ~= "function" then return nil end
	local pl = Players.GetLocal()
	if not pl then return nil end
	local sel = Player.GetSelectedUnits(pl)
	if type(sel) ~= "table" or #sel ~= 1 or sel[1] ~= me then return nil end
	local lower = R.lower_hud_panel
	if not lower or not lower:IsValid() or not lower:IsVisible() then return nil end
	return me
end

function H.inv_panel_bounds(p, scr)
	if not p or not p:IsValid() or not p:IsVisible() then return nil end
	local b = p:GetBounds()
	if not b or not b.w or not b.h or b.w < 18 or b.h < 18 or b.x < 0 or b.y < 0 or b.x + b.w > scr.x or b.y + b.h > scr.y then return nil end
	return b
end

function H.refresh_inv_rects(scr, clk)
	local lower = R.lower_hud_panel
	local same_res = R.inv_rects_w == scr.x and R.inv_rects_h == scr.y
	if lower and lower:IsValid() and same_res and clk >= R.inv_rects_at and clk - R.inv_rects_at < 0.35 then return end
	local hom = type(_G) == "table" and _G["HudOverlayManager"] or nil
	if type(hom) ~= "table" then hom = nil end
	lower = hom and type(hom.lower_hud_panel) == "function" and hom:lower_hud_panel() or nil
	if not (lower and lower:IsValid()) and Panorama and type(Panorama.GetPanelByPath) == "function" then
		lower = Panorama.GetPanelByPath({ "DotaHud", "Hud", "HUDElements", "lower_hud" })
	end
	R.lower_hud_panel = lower
	R.inv_rects_at, R.inv_rects_w, R.inv_rects_h = clk, scr.x, scr.y
	R.inv_badge_cache_at = -999
	if not lower or not lower:IsValid() or not lower:IsVisible() then return end
	for i = 1, #R.inv_slots do
		local slot = R.inv_slots[i]
		local id = slot == "neutral" and "inventory_neutral_slot" or ("inventory_slot_" .. slot)
		local p
		if slot ~= "neutral" and hom and type(hom.GetInventorySlotPanel) == "function" then
			p = hom:GetInventorySlotPanel(slot)
			if p and type(hom.is_inventory_slot_panel_valid) == "function" and not hom:is_inventory_slot_panel_valid(slot) then p = nil end
		end
		if not (p and p:IsValid()) then
			p = lower:FindChildTraverse(id)
			if not p and Panorama and type(Panorama.GetPanelByName) == "function" then p = Panorama.GetPanelByName(id, false) end
		end
		local b = H.inv_panel_bounds(p, scr)
		R.inv_panels[slot], R.inv_rects[slot] = b and p or nil, b
	end
end

function H.hud_slot_item(unit, slot, known)
	if slot ~= "neutral" then
		return NPC.GetItemByIndex(unit, slot)
	end
	if type(NPC.GetItem) ~= "function" then return nil end
	if known then return NPC.GetItem(unit, known, true) end
	local defaults = K.MS_DEFAULTS.neutral_items
	for i = 1, #defaults do
		local it = NPC.GetItem(unit, defaults[i][1], true)
		if it and Entity.IsAbility(it) and Ability.GetName(it) == defaults[i][1] then return it end
	end
end

function H.hud_slot_permission(name, info)
	if info.neutral then return ui.neutral_items:Get(info.item) == true and 2 or 0 end
	return H.item_permission(name)
end

function H.hud_slot_status(permission, info)
	local cause
	if not cfg.items_enable then
		cause = "esp_hud_items_off"
	elseif info.neutral and not cfg.neutrals_enable then
		cause = "esp_hud_neutral_off"
	elseif (permission % 2 == 1) and not cfg.linken_enable then
		cause = "esp_hud_shield_off"
	end
	local paused = cause ~= nil and not (cause == "esp_hud_shield_off" and permission ~= 1)
	local label = permission == 0 and "esp_badge_off" or permission == 1 and "esp_hud_shield" or "esp_badge_on"
	return label, paused, cause
end

function H.hud_input_open()
	if Menu and type(Menu.Opened) == "function" and Menu.Opened() then return false end
	if Input.IsInputCaptured() or (type(Input.IsPopupOpen) == "function" and Input.IsPopupOpen()) then return false end
	local bc = Enum.ButtonCode
	if (bc.KEY_LALT and Input.IsKeyDown(bc.KEY_LALT, true)) or (bc.KEY_RALT and Input.IsKeyDown(bc.KEY_RALT, true)) then return false end
	return true
end

function H.hud_inside(rect, x, y)
	return x >= rect.x and x < rect.x + rect.w and y >= rect.y and y < rect.y + rect.h
end

function H.hud_badge_valid(h)
	if not (cfg.enable and state.is_hero_active and cfg.draw_enable and cfg.inv_badges and H.hud_input_open() and H.can_toggle_badge()) then return false end
	if not H.hud_inside(h, Input.GetCursorPos()) then return false end
	local current = H.selected_hud_unit(Heroes.GetLocal())
	if not current or current ~= h.unit or h.panel ~= R.inv_panels[h.slot] then return false end
	local b = H.inv_panel_bounds(h.panel, Render.ScreenSize())
	if not b or b.x ~= h.bx or b.y ~= h.by or b.w ~= h.bw or b.h ~= h.bh then return false end
	local it = H.hud_slot_item(current, h.slot, h.item_nm)
	if not it or it ~= h.item or not Entity.IsAbility(it) or Ability.GetName(it) ~= h.item_nm then return false end
	if type(Ability.GetOwner) == "function" and Ability.GetOwner(it) ~= current then return false end
	return true
end

function H.draw_inventory_badges(me, scr, theme, clk)
	local hits = R.inv_hits
	local count = #hits
	for i = count, 1, -1 do hits[i] = nil end
	if not cfg.inv_badges then return end
	if not R.inv_slots then R.inv_slots = {0, 1, 2, 3, 4, 5, "neutral"} end
	H.refresh_inv_rects(scr, clk)
	local unit = H.selected_hud_unit(me)
	if not unit then
		R.inv_badge_unit = nil
		return
	end
	local cache = R.inv_badge_cache
	if not cache then
		cache = {}
		R.inv_badge_cache = cache
	end
	if unit ~= R.inv_badge_unit or clk < R.inv_badge_cache_at or clk - R.inv_badge_cache_at >= 0.08 then
		R.inv_badge_unit, R.inv_badge_cache_at = unit, clk
		for i = 1, #R.inv_slots do
			local slot = R.inv_slots[i]
			local panel = R.inv_panels[slot]
			local b = H.inv_panel_bounds(panel, scr)
			R.inv_rects[slot] = b
			local it = b and H.hud_slot_item(unit, slot) or nil
			local name = it and Entity.IsAbility(it) and Ability.GetName(it) or nil
			local info = name and K.HUD_INV_ITEMS[name] or nil
			if info and (slot == "neutral") == (info.neutral == true)
				and (type(Ability.GetOwner) ~= "function" or Ability.GetOwner(it) == unit) then
				local ent = cache[slot] or {}
				ent.item, ent.info, ent.item_nm, ent.unit = it, info, name, unit
				ent.slot, ent.panel, ent.permission = slot, panel, H.hud_slot_permission(name, info)
				ent.bx, ent.by, ent.bw, ent.bh = b.x, b.y, b.w, b.h
				cache[slot] = ent
			else
				cache[slot] = nil
			end
		end
	end
	if not next(cache) then return end
	local accent = theme.primary
	local size = math.max(9, math.floor(scr.y / 102))
	local lang = localization.GetLanguage()
	local labels = R.inv_lbl_cache
	if not labels or labels.lang ~= lang or labels.size ~= size then
		labels = {lang = lang, size = size}
		for _, k in ipairs({"esp_badge_on", "esp_badge_off", "esp_hud_shield"}) do
			local label = L(k)
			labels[k] = {text = label, ts = H.text_size(R.font_b, size, label)}
		end
		labels.width = math.max(30, math.floor(math.max(labels.esp_badge_on.ts.x, labels.esp_badge_off.ts.x) + 10))
		R.inv_lbl_cache = labels
	end
	local mx, my = Input.GetCursorPos()
	local input_open = H.hud_input_open()
	local can_click = input_open and H.can_toggle_badge()
	for i = 1, #R.inv_slots do
		local ent = cache[R.inv_slots[i]]
		if ent and ent.panel:IsValid() and ent.panel:IsVisible() then
			local key, paused, cause = H.hud_slot_status(ent.permission, ent.info)
			local on_flag = ent.permission ~= 0
			local text, ts = labels[key].text, labels[key].ts
			local w = math.min(ent.bw - 2, math.max(labels.width, math.ceil(ts.x + 8)))
			local h = math.min(ent.bh - 2, math.max(16, math.floor(ts.y + 5)))
			local x, y = math.floor(ent.bx + ent.bw - w - 1), math.floor(ent.by + 1)
			ent.x, ent.y, ent.w, ent.h = x, y, w, h
			local hover = H.hud_inside(ent, mx, my)
			local alpha = paused and 0.57 or 1
			H.panel_fill(x, y, w, h, H.panel_alpha(theme.main_background, 0.92), 3)
			if on_flag then H.panel_fill(x, y, w, h, H.panel_alpha(accent, 0.16 * alpha), 3) end
			local border = (hover and can_click) and accent or (on_flag and H.panel_alpha(accent, 0.58 * alpha) or H.panel_alpha(theme.outline, alpha))
			Render.Rect(Vec2(x, y), Vec2(x + w, y + h), border, 3, Enum.DrawFlags.RoundCornersAll, 1.0)
			local color = H.panel_alpha(on_flag and accent or theme.primary_widgets_text, alpha)
			local fit, mt = text, ts
			if ts.x > w - 2 then
				fit = H.fit_text(R.font_b, size, text, w - 2)
				mt = H.text_size(R.font_b, size, fit)
			end
			Render.Text(R.font_b, size, fit, Vec2(x + math.floor((w - mt.x) * 0.5), y + math.floor((h - mt.y) * 0.5)), color)
			if cause then
				H.panel_fill(x + 3, y + h - 2, w - 6, 1, theme.indication_inactive, 0)
			end
			if hover and input_open then
				local mask = ent.permission
				if mask >= 4 and not cfg.linken_enable then mask = mask - mask % 2 end
				local tip = cause or (mask == 1 and "esp_hud_shield_only") or (mask == 3 and "esp_hud_both")
					or (mask == 4 and "esp_hud_escape_only") or (mask == 5 and "esp_hud_escape_lk")
					or (mask == 6 and "esp_hud_escape_combo") or (mask == 7 and "esp_hud_escape_all")
				if tip then
					H.draw_hud_tag(scr, theme, Vec2(x + w * 0.5, y - 35), L(tip), cause and theme.indication_inactive or accent)
				end
			end
			hits[#hits+1] = ent
		end
	end
end

function H.poll_hud_press(clk)
	local p = R.vis_press
	if not p then return end
	if p.kind == "item" and not p.cancel and not H.hud_badge_valid(p) then p.cancel = true end
	if Input.IsKeyDown(Enum.ButtonCode.KEY_MOUSE1, true) then
		p.released_at = nil
	elseif not p.released_at then
		p.released_at = clk
	elseif clk < p.released_at or clk - p.released_at > 0.2 then
		R.vis_press = nil
	end
end

function H.on_unit_inventory_updated(data)
	local me = Heroes and type(Heroes.GetLocal) == "function" and Heroes.GetLocal() or nil
	if data == nil or data == me then
		R.inv_badge_cache_at = -999
		local p = R.vis_press
		if p and p.kind == "item" and not H.hud_badge_valid(p) then p.cancel = true end
	end
end

function H.clear_visual_hits()
	if not cfg.draw_enable or not state.is_hero_active then state.hud.inspect = nil end
	if R.inv_hits then
		for i = #R.inv_hits, 1, -1 do
			R.inv_hits[i] = nil
		end
	end
	if R.vis_press then
		R.vis_press.cancel = true
		H.poll_hud_press(os.clock())
	end
	local hud = state.hud
	if hud then
		H.end_panel_drag()
		hud.kb_rect = nil
	end
end

function H.draw_visuals()
	local me = Heroes and type(Heroes.GetLocal) == "function" and Heroes.GetLocal() or nil
	if not me or not Entity.IsEntity(me) then
		H.clear_visual_hits()
		return
	end
	H.ensure_render()
	local clk = (os and type(os.clock) == "function") and os.clock() or 0
	H.poll_hud_press(clk)
	if R.panel_prev_clk == nil or clk < R.panel_prev_clk then
		R.panel_dt = 0.016
	else
		R.panel_dt = H.clamp(clk - R.panel_prev_clk, 0.001, 0.1)
	end
	R.panel_prev_clk = clk
	R.panel_time = (R.panel_time or 0) + R.panel_dt
	local scr = Render.ScreenSize()
	if not scr or scr.x <= 0 or scr.y <= 0 then
		H.clear_visual_hits()
		return
	end
	local theme = H.panel_theme(false)
	local now = (GameRules and type(GameRules.GetGameTime) == "function") and GameRules.GetGameTime() or clk
	local alive = Entity.IsAlive(me)
	if alive then
		H.draw_e_range_rings(me, scr)
		H.draw_insec_arrow(me, scr, theme, now)
		local marker = cfg.target_marker and state.active_mode and not state.orders.cancelled and H.hud_target(state.active_mode)
		H.draw_hud_training(scr, theme, now)
		if marker then H.draw_target_marker(me, scr, marker) end
	end
	H.draw_keybinds_panel(me, scr, theme, now)
	H.draw_inventory_badges(me, scr, theme, clk)
	H.draw_last_attempt(me, scr, theme)
end

function H.on_vis_key(data)
	if not data or data.key ~= Enum.ButtonCode.KEY_MOUSE1 then return true end
	local p = R.vis_press
	if data.event == Enum.EKeyEvent.EKeyEvent_KEY_UP then
		R.vis_press = nil
		if not p or p.kind == "game" then return true end
		if p.kind == "drag" then
			H.kb_panel_on_key(data)
		elseif not p.cancel and H.hud_badge_valid(p) and p.permission == H.hud_slot_permission(p.item_nm, p.info) then
			local enable = p.permission == 0
			if p.info.neutral then
				ui.neutral_items:Set(p.info.item, enable)
			else
				H.toggle_item_permission(p.item_nm, enable)
			end
			if R.inv_badge_cache and R.inv_badge_cache[p.slot] then
				R.inv_badge_cache[p.slot].permission = H.hud_slot_permission(p.item_nm, p.info)
			end
			H.invalidate_ms_cache()
		end
		return false
	end
	if data.event ~= Enum.EKeyEvent.EKeyEvent_KEY_DOWN then return true end
	if p then
		if p.kind == "item" and not H.hud_badge_valid(p) then p.cancel = true end
		return p.kind == "game"
	end
	if not cfg.enable or not cfg.draw_enable or not state.is_hero_active then return true end
	p = { kind = "game" }
	R.vis_press = p
	if not H.hud_input_open() then return true end
	local mx, my = Input.GetCursorPos()
	for i = 1, #R.inv_hits do
		local h = R.inv_hits[i]
		if H.hud_inside(h, mx, my) then
			if not H.hud_badge_valid(h) then return true end
			for key, val in pairs(h) do p[key] = val end
			p.kind = "item"
			p.permission = H.hud_slot_permission(p.item_nm, p.info)
			return false
		end
	end
	if not H.kb_panel_on_key(data) then
		p.kind = "drag"
		return false
	end
	return true
end

local script = {}

function H.ensure_render()
	if not R.font_b then
		R.font_b = Render.LoadFont("Inter", Enum.FontCreate.FONTFLAG_ANTIALIAS, Enum.FontWeight.BOLD)
		R.font_n = Render.LoadFont("Inter", Enum.FontCreate.FONTFLAG_ANTIALIAS, Enum.FontWeight.NORMAL)
	end
	if not R.ring_cos then
		local cos_t = {}
		local sin_t = {}
		local segs = 36
		local step = (math.pi * 2) / segs
		for i = 1, segs do
			local ang = (i - 1) * step
			cos_t[i] = math.cos(ang)
			sin_t[i] = math.sin(ang)
		end
		R.ring_cos = cos_t
		R.ring_sin = sin_t
	end
end

function H.img(path)
	if not path then return nil end
	local h = R.imgs[path]
	if h == nil then
		h = Render.LoadImage(path)
		R.imgs[path] = h
	end
	return h
end

function H.text_size(font, sz, txt)
	local k = (font == R.font_b and "b:" or "n:") .. tostring(sz) .. ":" .. tostring(txt)
	local v = R.tsz_cache[k]
	if v then return v end
	if R.tsz_count > 512 then
		R.tsz_cache = {}
		R.tsz_count = 0
	end
	v = Render.TextSize(font, sz, txt)
	R.tsz_cache[k] = v
	R.tsz_count = R.tsz_count + 1
	return v
end

function H.panel_alpha(col, mul)
	if not col then
		return Color(255, 255, 255, math.floor(H.clamp(255 * (mul or 1), 0, 255)))
	end
	local a = math.floor(H.clamp((col.a or 255) * (mul or 1), 0, 255))
	return Color(col.r or 255, col.g or 255, col.b or 255, a)
end

function H.panel_theme(force)
	local clk = (os and type(os.clock) == "function") and os.clock() or 0
	if not force and R.theme_cache and clk < R.theme_next_at and clk >= R.theme_last_at then
		return R.theme_cache
	end
	local st = nil
	if Menu and type(Menu.Style) == "function" then
		st = Menu.Style()
	end
	if type(st) ~= "table" then
		st = {}
	end
	local primary_col = st.primary
	if not primary_col and Menu and type(Menu.Style) == "function" then
		primary_col = Menu.Style("primary")
	end
	local blur_ref = R.blur_ref
	if not blur_ref and Menu and type(Menu.Find) == "function" then
		blur_ref = Menu.Find("SettingsHidden", "", "", "", "Visual", "Menu Blur Factor")
		R.blur_ref = blur_ref
	end
	local blur_val = 0
	if blur_ref and type(blur_ref.Get) == "function" then
		local raw_b = blur_ref:Get()
		if type(raw_b) == "number" then
			blur_val = H.clamp(raw_b, 0, 1.5)
		end
	end
	R.panel_blur_strength = blur_val
	local t = {
		main_background = st.main_background or Color(15, 16, 20, 240),
		left_tabs_background = st.left_tabs_background or Color(19, 22, 29, 244),
		group_background = st.group_background or Color(22, 24, 30, 235),
		button_background = st.button_background or Color(32, 35, 44, 235),
		button_active_background = st.button_active_background or Color(46, 54, 70, 235),
		input_text_bg = st.input_text_bg or Color(18, 21, 28, 230),
		outline = st.outline or Color(255, 255, 255, 28),
		primary = primary_col or Color(102, 217, 138, 255),
		primary_widgets_text = st.primary_widgets_text or Color(236, 240, 246, 255),
		active_widgets_text = st.active_widgets_text or Color(255, 255, 255, 255),
		section_group_text = st.section_group_text or Color(148, 156, 170, 225),
		indication_active = st.indication_active or Color(94, 224, 140, 240),
		indication_inactive = st.indication_inactive or Color(232, 92, 86, 235),
	}
	R.theme_cache = t
	R.theme_last_at = clk
	R.theme_next_at = clk + 0.15
	return t
end

function H.primary_color()
	local t = H.panel_theme(false)
	return t.primary
end

function H.sync_hero_binds(me)
	local is_hero = me ~= nil and NPC.GetUnitName(me) == K.HERO_NAME
	local on = ui.enable:Get() == true
	local show_island = is_hero and on
	local allow_bind = on and (me == nil or is_hero)
	local sig = (show_island and 1 or 0) + (allow_bind and 2 or 0)
	if state.binds_hero_sig == sig then return end
	state.binds_hero_sig = sig
	local binds = { ui.combo_key, ui.insec_key, ui.save_key, ui.escape_key, ui.trade_key }
	for i = 1, #binds do
		local b = binds[i]
		if b then
			b:ShowInBindIsland(show_island)
			b:Disabled(not allow_bind)
		end
	end
end

function H.upd_script_path()
	local sdir = H.upd_scripts_dir()
	if debug and type(debug.getinfo) == "function" then
		local info = debug.getinfo(1, "S")
		local src = info and info.source
		if type(src) == "string" and src:sub(1, 1) == "@" then
			local cand = src:sub(2):gsub("\\", "/")
			local base = cand:match("([^/]+)$")
			if cand ~= "" and cand:find("%.lua$") and base and not H.upd_is_browser_dup_name(base) then
				if sdir and H.upd_can_open(sdir .. "/" .. base) then
					return sdir .. "/" .. base
				end
				if H.upd_read_file(cand) ~= nil then
					return cand
				end
			end
		end
	end
	local files = H.upd_scan_files(true)
	if #files == 1 and not H.upd_is_browser_dup_name(files[1].name) then
		return files[1].path
	end
	if sdir then
		return sdir .. "/" .. K.UPD_FILE
	end
	return nil
end

function H.upd_refresh_ui()
	if not ui.upd_status then
		return
	end
	local u = state.upd
	local st = u.st
	local cur = K.VERSION
	local lat = u.latest or cur
	local mode = ui.upd_mode and ui.upd_mode:Get() or 0
	local text = cur
	if (u.dup_warn or 0) > 0 then
		text = string.format(L("esp_upd_st_dup"), cur, u.dup_warn)
	elseif u.checked_latest then
		text = string.format(L("esp_upd_st_idle"), cur)
	elseif #K.UPD_MIRRORS == 0 then
		text = cur
	elseif mode == 2 then
		text = string.format(L("esp_upd_st_off"), cur)
	end
	if st == "checking" then
		text = string.format(L("esp_upd_st_checking"), cur)
	elseif st == "downloading" then
		text = string.format(L("esp_upd_st_downloading"), lat)
	elseif st == "avail" then
		text = string.format(L("esp_upd_st_avail"), lat)
	elseif st == "ready" then
		text = string.format(L("esp_upd_st_ready"), lat)
	elseif st == "err" then
		text = string.format(L("esp_upd_st_err"), cur)
	elseif st == "nowrite" then
		text = string.format(L("esp_upd_st_nowrite"), lat)
	end
	u.last_lang = localization.GetLanguage()
	u.last_mode = mode
	ui.upd_status:ForceLocalization(text)
	ui.upd_status:Name(text)
	if ui.upd_reload then
		ui.upd_reload:Visible(u.pending_reload == true or u.dup_reload_at ~= nil)
	end
end

function H.upd_mirror_url(mirror, ref, file)
	local url = mirror.base .. ref .. "/" .. file
	if mirror.bust and ref == "main" and os and type(os.time) == "function" then
		url = url .. "?t=" .. tostring(math.floor(os.time()))
	end
	return url
end

function H.upd_fetch(urls, idx, timeout_sec, validate_fn, on_done, is_stale_fn)
	if is_stale_fn and is_stale_fn() then
		return
	end
	if not HTTP or type(HTTP.Request) ~= "function" then
		on_done(false, "no_http")
		return
	end
	local url = urls[idx]
	if not url then
		on_done(false, "no_url")
		return
	end
	local settled = false
	local sent = HTTP.Request("GET", url, { timeout = timeout_sec or 8, headers = { ["User-Agent"] = "Umbrella-" .. K.DB_KEY } }, function(res)
		if settled or (is_stale_fn and is_stale_fn()) then
			return
		end
		settled = true
		local body = res and res.response or nil
		local ok = res and tonumber(res.code) == 200 and type(body) == "string" and #body > 0
		if ok and validate_fn then
			ok = validate_fn(body) == true
		end
		if ok then
			on_done(true, body)
			return
		end
		if idx < #urls then
			H.upd_fetch(urls, idx + 1, timeout_sec, validate_fn, on_done, is_stale_fn)
		else
			local err = res and (res.error_message or tostring(res.code or "err")) or "err"
			on_done(false, err)
		end
	end, K.DB_KEY .. "_upd_" .. tostring(idx))
	if sent == false and not settled then
		settled = true
		if idx < #urls then
			H.upd_fetch(urls, idx + 1, timeout_sec, validate_fn, on_done, is_stale_fn)
		else
			on_done(false, "send_fail")
		end
	end
end

function H.upd_fetch_ver(sources, idx, timeout_sec, cv_t, best_vt, last_err, on_done, is_stale_fn)
	if is_stale_fn and is_stale_fn() then
		return
	end
	if not HTTP or type(HTTP.Request) ~= "function" then
		on_done(false, "no_http")
		return
	end
	local src = sources[idx]
	if not src or type(src.url) ~= "string" then
		if best_vt then
			on_done(true, best_vt)
		else
			on_done(false, last_err or "no_url")
		end
		return
	end
	local url = src.url
	if src.bust and os and type(os.time) == "function" then
		url = url .. "?t=" .. tostring(math.floor(os.time()))
	end
	local next_is_fresh = sources[idx + 1] ~= nil and sources[idx + 1].fresh == true
	local function advance(next_best, next_err)
		if src.fresh and (not next_is_fresh) and next_best and cv_t and H.upd_ver_cmp(next_best, cv_t) > 0 then
			on_done(true, next_best)
			return
		end
		if idx < #sources then
			H.upd_fetch_ver(sources, idx + 1, timeout_sec, cv_t, next_best, next_err, on_done, is_stale_fn)
		elseif next_best then
			on_done(true, next_best)
		else
			on_done(false, next_err or "ver")
		end
	end
	local settled = false
	local sent = HTTP.Request("GET", url, {
		timeout = timeout_sec or 4,
		headers = {
			["User-Agent"] = "Umbrella-" .. K.DB_KEY,
			["Cache-Control"] = "no-cache",
		},
	}, function(res)
		if settled then
			return
		end
		settled = true
		if is_stale_fn and is_stale_fn() then
			return
		end
		local body = res and res.response or nil
		local vt = nil
		if res and tonumber(res.code) == 200 and type(body) == "string" and #body > 0 then
			vt = H.upd_extract_ver(body, src.kind)
		end
		local next_best = best_vt
		local next_err = last_err
		if vt then
			if not next_best or H.upd_ver_cmp(vt, next_best) > 0 then
				next_best = vt
			end
		else
			next_err = res and (res.error_message or tostring(res.code or "ver")) or "ver"
		end
		advance(next_best, next_err)
	end, K.DB_KEY .. "_updv_" .. tostring(idx))
	if sent == false and not settled then
		settled = true
		advance(best_vt, last_err or "send_fail")
	end
end

function H.upd_parse_changelog(body, target_ver)
	if type(body) ~= "string" or #body == 0 then
		return nil
	end
	local ru_list, en_list = {}, {}
	local tgt_v = H.upd_parse_ver(target_ver)
	local in_target = false
	local matched_any = false
	local saw_hdr = false
	local cur_lang = nil
	for raw in body:gmatch("[^\r\n]+") do
		local line = raw:gsub("^%s+", ""):gsub("%s+$", "")
		local hdr = line:match("^%[(.-)%]$")
		if hdr then
			saw_hdr = true
			local hv = H.upd_parse_ver(hdr)
			if tgt_v and hv and H.upd_ver_cmp(hv, tgt_v) == 0 then
				in_target = true
				matched_any = true
				cur_lang = nil
			elseif not tgt_v and not matched_any then
				in_target = true
				matched_any = true
				cur_lang = nil
			elseif in_target then
				break
			end
		elseif in_target or (not saw_hdr and not tgt_v) then
			local low = line:lower()
			if low == "ru:" then
				cur_lang = "ru"
			elseif low == "en:" then
				cur_lang = "en"
			elseif cur_lang and (line:sub(1, 1) == "-" or line:sub(1, 1) == "*") then
				local item = line:sub(2):gsub("^%s+", ""):gsub("%s+$", "")
				if item ~= "" then
					local dst = (cur_lang == "ru") and ru_list or en_list
					if #dst < 6 then
						dst[#dst + 1] = item
					end
				end
			end
		end
	end
	if #ru_list == 0 and #en_list == 0 then
		return nil
	end
	if #ru_list == 0 then
		ru_list = en_list
	end
	if #en_list == 0 then
		en_list = ru_list
	end
	return { ru = ru_list, en = en_list }
end

function H.upd_fetch_changelog(target_ver, on_done, is_stale_fn)
	local urls = {}
	for _, m in ipairs(K.UPD_MIRRORS) do
		urls[#urls + 1] = H.upd_mirror_url(m, target_ver, "changelog.txt")
	end
	for _, m in ipairs(K.UPD_MIRRORS) do
		urls[#urls + 1] = H.upd_mirror_url(m, "main", "changelog.txt")
	end
	H.upd_fetch(urls, 1, 6, function(body)
		return type(body) == "string" and #body > 0 and not body:find("^%s*<") and H.upd_parse_changelog(body, target_ver) ~= nil
	end, function(ok, body)
		if ok then
			on_done(H.upd_parse_changelog(body, target_ver))
		else
			on_done(nil)
		end
	end, is_stale_fn)
end

function H.upd_open_card(mode)
	local u = state.upd
	u.card_open = true
	u.card_mode = mode or "whatsnew"
	u.card_opened_at = os.clock()
	u.mouse_down = false
	u.scroll = 0
	u.max_scroll = 0
	u.sb_rect = nil
	u.sb_drag = nil
end

function H.upd_wrap_lines(font, fsz, text, max_w)
	local lines = {}
	local cur = ""
	for word in tostring(text or ""):gmatch("%S+") do
		local cand = (cur == "") and word or (cur .. " " .. word)
		if cur ~= "" and Render.TextSize(font, fsz, cand).x > max_w then
			lines[#lines + 1] = cur
			cur = word
		else
			cur = cand
		end
	end
	if cur ~= "" then
		lines[#lines + 1] = cur
	end
	if #lines == 0 then
		lines[1] = ""
	end
	return lines
end

function H.upd_notes_for_card()
	local u = state.upd
	local lang = localization.GetLanguage()
	local is_ru = (lang == "ru")
	if u.card_mode == "avail" or u.card_mode == "downloading" or u.card_mode == "ready" then
		if u.remote_notes then
			local list = is_ru and u.remote_notes.ru or u.remote_notes.en
			if list and #list > 0 then
				return list
			end
		end
		return { L("esp_upd_card_fallback") }
	end
	local local_list = is_ru and K.CHANGELOG.ru or K.CHANGELOG.en
	if local_list and #local_list > 0 then
		return local_list
	end
	return K.CHANGELOG.en or { L("esp_upd_card_fallback") }
end

function H.upd_sections_for_card()
	local u = state.upd
	if u.card_mode == "avail" or u.card_mode == "downloading" or u.card_mode == "ready" then
		return { { ver = tostring(u.latest or K.VERSION), items = H.upd_notes_for_card() } }
	end
	local is_ru = (localization.GetLanguage() == "ru")
	local hist = K.CHANGELOG_HISTORY
	if type(hist) == "table" and #hist > 0 then
		local out = {}
		for i = 1, #hist do
			local e = hist[i]
			local list = (is_ru and e.ru or e.en) or e.en
			if list and #list > 0 then
				out[#out + 1] = { ver = e.ver, items = list }
			end
		end
		if #out > 0 then
			return out
		end
	end
	return { { ver = K.VERSION, items = H.upd_notes_for_card() } }
end

function H.upd_get_layout(text_w)
	local u = state.upd
	local lang = localization.GetLanguage()
	local c = u.layout_cache
	if c
		and c.mode == u.card_mode
		and c.latest == u.latest
		and c.notes == u.remote_notes
		and c.lang == lang
		and c.text_w == text_w
		and c.font_n == R.font_n
		and c.font_b == R.font_b
	then
		return c
	end
	local sections = H.upd_sections_for_card()
	local multi_ver = (#sections > 1)
	local wrapped_secs = {}
	local y = 0
	for s_i = 1, #sections do
		local sec = sections[s_i]
		local s_items = sec.items or {}
		local sy0 = y
		local v_lbl = tostring(sec.ver or "")
		local vpw = 0
		if multi_ver then
			vpw = Render.TextSize(R.font_b, 11, v_lbl).x + 12
			y = y + 24
		end
		local w_bullets = {}
		for b_i = 1, #s_items do
			local lines = H.upd_wrap_lines(R.font_n, 13, s_items[b_i], text_w)
			local bh = #lines * 17
			local by0 = y
			w_bullets[#w_bullets + 1] = { lines = lines, bh = bh, y0 = by0, y1 = by0 + bh }
			y = y + bh + 6
		end
		if multi_ver and s_i < #sections then
			y = y + 8
		end
		wrapped_secs[#wrapped_secs + 1] = { ver = v_lbl, vpw = vpw, y0 = sy0, y1 = y, bullets = w_bullets }
	end
	c = {
		mode = u.card_mode,
		latest = u.latest,
		notes = u.remote_notes,
		lang = lang,
		text_w = text_w,
		font_n = R.font_n,
		font_b = R.font_b,
		multi_ver = multi_ver,
		content_h = y,
		sections = wrapped_secs,
	}
	u.layout_cache = c
	return c
end

function H.upd_dl_mark(active)
	local has_db = (type(db) == "userdata" or type(db) == "table")
	if not has_db then return end
	local k = "__better_dl_" .. K.DB_KEY
	if active then
		local now_ep = (os and type(os.time) == "function") and os.time() or math.floor(os.clock())
		db[k] = tostring(now_ep)
		local idx_s = db["__better_uc_ids"]
		if type(idx_s) ~= "string" or idx_s == "" then
			db["__better_uc_ids"] = K.DB_KEY
		elseif not (("," .. idx_s .. ","):find("," .. K.DB_KEY .. ",", 1, true)) then
			db["__better_uc_ids"] = idx_s .. "," .. K.DB_KEY
		end
	elseif db[k] ~= nil then
		db[k] = nil
	end
end

function H.upd_any_other_downloading()
	local has_db = (type(db) == "userdata" or type(db) == "table")
	if not has_db then return false end
	local now_ep = (os and type(os.time) == "function") and os.time() or math.floor(os.clock())
	local ids = { "invoker_pro", "tinker_pro", "arc_pro", "pudge_pro", "chen_pro", "meepo_pro", "techies_pro", "rubick_pro", "earth_spirit_pro" }
	local idx_s = db["__better_uc_ids"]
	if type(idx_s) == "string" and idx_s ~= "" then
		for tok in idx_s:gmatch("[^,]+") do
			if tok ~= "" then
				ids[#ids + 1] = tok
			end
		end
	end
	local seen = {}
	for i = 1, #ids do
		local id = ids[i]
		if id ~= K.DB_KEY and not seen[id] then
			seen[id] = true
			local raw = db["__better_dl_" .. id]
			local ts = tonumber(raw)
			if ts and math.abs(now_ep - ts) <= 15 then
				return true
			elseif ts and math.abs(now_ep - ts) > 30 then
				db["__better_dl_" .. id] = nil
			end
		end
	end
	return false
end

function H.upd_install(target_ver, manual)
	local u = state.upd
	local clk_now = os.clock()
	if u.st == "downloading" and clk_now >= (u.busy_since or 0) and (clk_now - (u.busy_since or 0)) <= 125 then
		return
	end
	u.req_id = (u.req_id or 0) + 1
	local my_id = u.req_id
	u.st = "downloading"
	u.busy_since = clk_now
	u.latest = target_ver
	u._dl_hb_at = u.busy_since
	H.upd_dl_mark(true)
	H.upd_refresh_ui()
	local urls = {}
	for _, m in ipairs(K.UPD_MIRRORS) do
		urls[#urls + 1] = H.upd_mirror_url(m, target_ver, K.UPD_FILE)
	end
	H.upd_fetch(urls, 1, 15, function(body)
		return H.upd_validate_script(body, target_ver)
	end, function(ok, body)
		if u.req_id ~= my_id then
			return
		end
		H.upd_dl_mark(false)
		if not ok then
			u.st = "err"
			u.err = tostring(body or "dl")
			H.upd_refresh_ui()
			return
		end
		if body:sub(1, 3) == "\239\187\191" then
			body = body:sub(4)
		end
		local path = H.upd_script_path()
		local owned = path and H.upd_inspect_file(path, K.UPD_FILE)
		local wrote = owned and owned.known_ver and H.upd_ver_cmp(owned.ver_t, H.upd_parse_ver(target_ver)) == -1
			and H.upd_write_file(path, body) and H.upd_read_file(path) == body
		if not wrote then
			if Log and type(Log.Write) == "function" then
				local fail_why = (not path and "no_path")
					or ((not owned or not owned.known_ver) and "not_owned")
					or (H.upd_ver_cmp(owned.ver_t, H.upd_parse_ver(target_ver)) ~= -1 and "ver_not_older")
					or "write_fail"
				Log.Write("[" .. K.SCRIPT_TITLE .. "] Update write failed (" .. fail_why .. "): " .. tostring(path or "nil"))
			end
			u.st = "nowrite"
			u.err = "write"
			H.upd_refresh_ui()
			return
		end
		local _, kept = H.upd_clean_copies(path, body, H.upd_scan_files(true))
		u.dup_warn = kept > 0 and kept or nil
		H.upd_kv_set("upd_post_ver", target_ver)
		u.st = "ready"
		u.pending_reload = true
		local in_game_now = Engine and type(Engine.IsInGame) == "function" and Engine.IsInGame()
		local cur_mode = ui.upd_mode and ui.upd_mode:Get() or 0
		local auto_reload = (not manual) and (cur_mode == 1)
		u.force_reload = false
		u.reload_at = auto_reload and (os.clock() + 1.5) or nil
		if u.card_open then
			u.card_mode = "ready"
		end
		H.upd_refresh_ui()
		if Render and type(Render.CenteredNotification) == "function" then
			local toast_key = (auto_reload and not in_game_now) and "esp_upd_toast_ready" or "esp_upd_toast_ready_manual"
			Render.CenteredNotification(string.format(L(toast_key), target_ver), 5.0)
		end
	end, function()
		return u.req_id ~= my_id
	end)
end

function H.upd_check(manual)
	local u = state.upd
	local clk = os.clock()
	if u.st == "downloading" and clk >= (u.busy_since or 0) and (clk - (u.busy_since or 0)) <= 125 then
		return
	end
	if u.st == "checking" and clk >= (u.busy_since or 0) and (clk - (u.busy_since or 0)) <= 30 then
		return
	end
	local has_ver_src = type(K.UPD_VER_SOURCES) == "table" and #K.UPD_VER_SOURCES > 0
	local has_mirrors = type(K.UPD_MIRRORS) == "table" and #K.UPD_MIRRORS > 0
	if not has_ver_src and not has_mirrors then
		return
	end
	local mode = ui.upd_mode and ui.upd_mode:Get() or 0
	if not manual and mode == 2 then
		return
	end
	local cv_t = H.upd_parse_ver(K.VERSION)
	if not cv_t then
		u.st = "err"
		u.err = "ver"
		H.upd_refresh_ui()
		return
	end
	u.req_id = (u.req_id or 0) + 1
	local my_id = u.req_id
	local is_stale = function()
		return u.req_id ~= my_id
	end
	u.st = "checking"
	u.busy_since = clk
	H.upd_refresh_ui()
	local sources = {}
	if has_ver_src then
		for i = 1, #K.UPD_VER_SOURCES do
			sources[#sources + 1] = K.UPD_VER_SOURCES[i]
		end
	else
		for i = 1, #K.UPD_MIRRORS do
			local m = K.UPD_MIRRORS[i]
			sources[#sources + 1] = { name = m.name, url = m.base .. "main/version.txt", kind = "text", bust = m.bust == true, fresh = m.bust == true }
		end
	end
	H.upd_fetch_ver(sources, 1, 4, cv_t, nil, nil, function(ok, rv_t)
		if u.req_id ~= my_id then
			return
		end
		if not ok or type(rv_t) ~= "table" then
			u.st = "err"
			u.err = tostring(rv_t or "ver")
			H.upd_refresh_ui()
			return
		end
		local rv = string.format("v%d.%d.%d", rv_t[1], rv_t[2], rv_t[3])
		if H.upd_ver_cmp(rv_t, cv_t) <= 0 then
			u.checked_latest = true
			u.st = u.pending_reload and "ready" or "idle"
			H.upd_refresh_ui()
			if manual and not u.pending_reload and Render and type(Render.CenteredNotification) == "function" then
				Render.CenteredNotification(string.format(L("esp_upd_toast_latest"), K.VERSION), 4.0)
			end
			return
		end
		u.latest = rv
		local cur_mode = ui.upd_mode and ui.upd_mode:Get() or 0
		if not manual and cur_mode == 1 then
			H.upd_install(rv, false)
			return
		end
		u.st = "avail"
		H.upd_refresh_ui()
		H.upd_fetch_changelog(rv, function(notes)
			if u.req_id ~= my_id then
				return
			end
			u.remote_notes = notes
			local skip_ver = tostring(H.upd_kv_get("upd_skip_ver", "") or "")
			local in_game = Engine and type(Engine.IsInGame) == "function" and Engine.IsInGame()
			if manual or ((not in_game) and rv ~= skip_ver and u.auto_shown ~= rv) then
				u.auto_shown = rv
				H.upd_open_card("avail")
			elseif u.notified ~= rv then
				u.notified = rv
				if Render and type(Render.CenteredNotification) == "function" then
					Render.CenteredNotification(string.format(L("esp_upd_toast_avail"), rv), 6.0)
				end
			end
		end, is_stale)
	end, is_stale)
end

function H.upd_dedup_on_load()
	local gtab = (type(_G) == "table") and _G or nil
	local inst_key = "__" .. K.DB_KEY .. "_inst"
	local scan_key = "__" .. K.DB_KEY .. "_scan"
	local inst = gtab and gtab[inst_key] or nil
	if type(inst) == "table" then
		inst.loaded = true
	end
	if gtab then
		gtab[scan_key] = nil
	end
	local u = state.upd
	local removed, locked, need_reload = H.upd_consolidate_files()
	u.dup_warn = (locked > 0) and locked or nil
	if locked > 0 and Render and type(Render.CenteredNotification) == "function" then
		Render.CenteredNotification(string.format(L("esp_upd_toast_dedup_lock"), locked), 9.0)
	end
	if removed > 0 then
		if need_reload then
			H.upd_kv_set("dup_cleaned", tostring(removed))
			local now_ts = (os and type(os.time) == "function") and os.time() or 0
			local last_ts = tonumber(H.upd_kv_get("dup_reload_at", 0)) or 0
			if now_ts == 0 or (now_ts - last_ts) >= 60 then
				u.dup_reload_at = os.clock() + 1.0
				u.pending_reload = true
			elseif Render and type(Render.CenteredNotification) == "function" then
				Render.CenteredNotification(string.format(L("esp_upd_toast_dedup"), removed, K.UPD_FILE), 7.0)
			end
		elseif Render and type(Render.CenteredNotification) == "function" then
			Render.CenteredNotification(string.format(L("esp_upd_toast_dedup"), removed, K.UPD_FILE), 7.0)
		end
	end
	local prev_cleaned = tonumber(H.upd_kv_get("dup_cleaned", "")) or 0
	if prev_cleaned > 0 and not u.dup_reload_at then
		H.upd_kv_set("dup_cleaned", nil)
		if Render and type(Render.CenteredNotification) == "function" then
			Render.CenteredNotification(string.format(L("esp_upd_toast_dedup"), prev_cleaned, K.UPD_FILE), 7.0)
		end
	end
end

function H.upd_tick()
	local u = state.upd
	local clk = os.clock()
	if clk < (u.last_tick or 0) then
		u.next_tick = clk + K.UPD_CHECK_SEC
	elseif (clk - (u.last_tick or 0)) < 0.05 then
		return
	end
	u.last_tick = clk
	local lang = localization.GetLanguage()
	local cur_mode_ui = ui.upd_mode and ui.upd_mode:Get() or 0
	if u.last_lang ~= lang or u.last_mode ~= cur_mode_ui then
		H.upd_refresh_ui()
	end
	local in_game = Engine and type(Engine.IsInGame) == "function" and Engine.IsInGame()
	if (not u.post_checked) and not in_game then
		u.post_checked = true
		local pv = tostring(H.upd_kv_get("upd_post_ver", "") or "")
		if pv == K.VERSION then
			H.upd_kv_set("upd_post_ver", nil)
			H.upd_open_card("done")
		end
	end
	if u.dup_reload_at and clk >= u.dup_reload_at and not in_game then
		if H.upd_any_other_downloading() then
			u.dup_reload_at = clk + 1.0
			return
		end
		u.dup_reload_at = nil
		local now_ts = (os and type(os.time) == "function") and os.time() or 0
		if now_ts > 0 then
			H.upd_kv_set("dup_reload_at", now_ts)
		end
		H.upd_dl_mark(false)
		H.upd_stack_clear()
		if Engine and type(Engine.ReloadScriptSystem) == "function" then
			Engine.ReloadScriptSystem()
		end
		return
	end
	if u.st == "downloading" and (clk < (u._dl_hb_at or 0) or (clk - (u._dl_hb_at or 0)) >= 1.5) then
		u._dl_hb_at = clk
		H.upd_dl_mark(true)
	end
	if u.pending_reload and u.reload_at and clk >= u.reload_at then
		if cur_mode_ui ~= 1 then
			u.reload_at = nil
		elseif not in_game then
			if H.upd_any_other_downloading() then
				u.reload_at = clk + 1.0
				return
			end
			u.reload_at = nil
			H.upd_dl_mark(false)
			H.upd_stack_clear()
			if Engine and type(Engine.ReloadScriptSystem) == "function" then
				Engine.ReloadScriptSystem()
			end
			return
		end
	end
	if cur_mode_ui == 2 or #K.UPD_MIRRORS == 0 then
		return
	end
	if u.first then
		if clk < (u.start_clock or 0) or (clk - (u.start_clock or 0)) >= 2.0 then
			u.first = false
			u.next_tick = clk + K.UPD_CHECK_SEC
			H.upd_check(false)
		end
	elseif clk >= u.next_tick or u.next_tick > (clk + K.UPD_CHECK_SEC) then
		u.next_tick = clk + K.UPD_CHECK_SEC
		H.upd_check(false)
	end
end

function H.upd_draw_btn(id, bx, by, bw, bh, label, accent_fill, e, ac)
	local hov = Input.IsCursorInRect(bx, by, bw, bh)
	local u = state.upd
	u.btns[#u.btns + 1] = { id = id, x = bx, y = by, w = bw, h = bh }
	local bg, bdr, txt
	if accent_fill == "primary" then
		local boost = hov and 18 or 0
		bg = Color(math.min(255, ac.r + boost), math.min(255, ac.g + boost), math.min(255, ac.b + boost), math.floor((hov and 245 or 220) * e))
		bdr = Color(math.min(255, ac.r + 25), math.min(255, ac.g + 25), math.min(255, ac.b + 25), math.floor(235 * e))
		txt = Color(255, 255, 255, math.floor(255 * e))
	elseif accent_fill == "soft" then
		bg = Color(255, 255, 255, math.floor((hov and 26 or 14) * e))
		bdr = Color(255, 255, 255, math.floor((hov and 48 or 24) * e))
		txt = Color(230, 234, 242, math.floor(245 * e))
	else
		bg = Color(255, 255, 255, math.floor((hov and 16 or 6) * e))
		bdr = Color(255, 255, 255, math.floor((hov and 30 or 12) * e))
		txt = Color(175, 182, 196, math.floor((hov and 245 or 200) * e))
	end
	Render.FilledRect(Vec2(bx, by), Vec2(bx + bw, by + bh), bg, 6, Enum.DrawFlags.RoundCornersAll)
	Render.Rect(Vec2(bx, by), Vec2(bx + bw, by + bh), bdr, 6, Enum.DrawFlags.RoundCornersAll, 1)
	local tsz = H.text_size(R.font_b, 12, label)
	Render.Text(R.font_b, 12, label, Vec2(bx + math.floor((bw - tsz.x) * 0.5), by + math.floor((bh - tsz.y) * 0.5)), txt)
end

function H.upd_stack_clear()
	local gtab = (type(_G) == "table") and _G or nil
	local reg = gtab and gtab.__better_upd_cards or nil
	if type(reg) == "table" and reg[K.DB_KEY] ~= nil then
		reg[K.DB_KEY] = nil
	end
	local u = state.upd
	local has_db = (type(db) == "userdata" or type(db) == "table")
	if has_db and (not u or u._stack_db_at ~= 0) then
		if db["__better_uc_" .. K.DB_KEY] ~= nil then
			db["__better_uc_" .. K.DB_KEY] = nil
		end
	end
	if u then
		u._stack_db_at = 0
		u._stack_db_h = 0
		u._stack_op_ep = 0
	end
end

function H.upd_stack_collect(clk)
	local out = {}
	local seen = {}
	local now_ep = (os and type(os.time) == "function") and os.time() or math.floor(clk)
	local has_db = (type(db) == "userdata" or type(db) == "table")
	if has_db then
		local ids = { "invoker_pro", "tinker_pro", "arc_pro", "pudge_pro", "chen_pro", "meepo_pro", "techies_pro", "rubick_pro", K.DB_KEY }
		local idx_s = db["__better_uc_ids"]
		if type(idx_s) == "string" and idx_s ~= "" then
			for tok in idx_s:gmatch("[^,]+") do
				if tok ~= "" then
					ids[#ids + 1] = tok
				end
			end
		end
		for i = 1, #ids do
			local id = ids[i]
			if not seen[id] then
				local raw = db["__better_uc_" .. id]
				if type(raw) == "string" and raw ~= "" then
					local hs, os_s, ts_s = raw:match("^(%d+)|([%d%.]+)|(%d+)$")
					local h_v, op_v, ts_v = tonumber(hs), tonumber(os_s), tonumber(ts_s)
					if h_v and op_v and ts_v and math.abs(now_ep - ts_v) <= 3 then
						seen[id] = true
						out[#out + 1] = { id = id, h = h_v, opened_at = op_v }
					elseif ts_v and math.abs(now_ep - ts_v) > 8 then
						db["__better_uc_" .. id] = nil
					end
				end
			end
		end
	end
	local gtab = (type(_G) == "table") and _G or nil
	local reg = gtab and gtab.__better_upd_cards or nil
	if type(reg) == "table" then
		for k, v in pairs(reg) do
			if type(v) == "table" and clk >= (v.ts or 0) and (clk - (v.ts or 0)) <= 0.45 then
				if not seen[v.id] then
					seen[v.id] = true
					out[#out + 1] = { id = v.id, h = v.h or 260, opened_at = v.opened_at or 0 }
				end
			else
				reg[k] = nil
			end
		end
	end
	table.sort(out, function(a, b)
		if a.opened_at ~= b.opened_at then
			return (a.opened_at or 0) < (b.opened_at or 0)
		end
		return tostring(a.id) < tostring(b.id)
	end)
	return out
end

function H.upd_stack_pos(w, h, scr, clk, opened_at)
	local now_ep = (os and type(os.time) == "function") and os.time() or math.floor(clk)
	local op_ep = state.upd and state.upd._stack_op_ep
	if not op_ep or op_ep <= 0 then
		op_ep = now_ep
		if state.upd then state.upd._stack_op_ep = op_ep end
	end
	local gtab = (type(_G) == "table") and _G or nil
	if gtab then
		if type(gtab.__better_upd_cards) ~= "table" then
			gtab.__better_upd_cards = {}
		end
		gtab.__better_upd_cards[K.DB_KEY] = { id = K.DB_KEY, w = w, h = h, opened_at = op_ep, ts = clk }
	end
	local has_db = (type(db) == "userdata" or type(db) == "table")
	if has_db and state.upd then
		local h_i = math.floor(h)
		if clk < (state.upd._stack_db_at or 0) or (clk - (state.upd._stack_db_at or 0)) >= 0.45 or state.upd._stack_db_h ~= h_i then
			if (state.upd._stack_db_at or 0) == 0 then
				local idx_s = db["__better_uc_ids"]
				local cur_i = (type(idx_s) == "string") and idx_s or ""
				if not ("," .. cur_i .. ","):find("," .. K.DB_KEY .. ",", 1, true) then
					db["__better_uc_ids"] = (cur_i == "") and K.DB_KEY or (cur_i .. "," .. K.DB_KEY)
				end
			end
			state.upd._stack_db_at = clk
			state.upd._stack_db_h = h_i
			db["__better_uc_" .. K.DB_KEY] = string.format("%d|%.2f|%d", h_i, op_ep, now_ep)
		end
	end
	local list = H.upd_stack_collect(clk)
	if #list == 0 then
		return math.max(12, math.floor(scr.x - w - 20)), 64
	end
	local col = 0
	local y_cur = 64
	for i = 1, #list do
		local it = list[i]
		if it.id == K.DB_KEY then
			if y_cur > 64 and (y_cur + h) > (scr.y - 24) then
				col = col + 1
				y_cur = 64
			end
			break
		end
		local ih = it.h or 260
		if y_cur > 64 and (y_cur + ih) > (scr.y - 24) then
			col = col + 1
			y_cur = 64
		end
		y_cur = y_cur + ih + 12
	end
	local px = math.max(12, math.floor(scr.x - w - 20 - col * (w + 14)))
	return px, y_cur
end

function H.upd_is_top_card(clk)
	local list = H.upd_stack_collect(clk)
	if #list == 0 then return true end
	return list[#list].id == K.DB_KEY
end

function H.upd_draw_card()
	local u = state.upd
	if not u.card_open then
		H.upd_stack_clear()
		if u.card_rect ~= nil then
			u.card_rect = nil
			u.btns = {}
			u.sb_rect = nil
			u.sb_drag = nil
		end
		return
	end
	local in_game = Engine and type(Engine.IsInGame) == "function" and Engine.IsInGame()
	if in_game and u.card_mode == "done" then
		u.card_open = false
		H.upd_stack_clear()
		u.card_rect = nil
		u.btns = {}
		u.sb_rect = nil
		u.sb_drag = nil
		return
	end
	H.ensure_render()
	local scr = Render.ScreenSize()
	local ac = H.primary_color()
	local clk = os.clock()
	local t = H.clamp((clk - (u.card_opened_at or clk)) / 0.18, 0, 1)
	local inv_t = 1 - t
	local e = 1 - inv_t * inv_t * inv_t

	local w = 368
	local pad = 16
	local text_w = w - pad * 2 - 26
	local layout = H.upd_get_layout(text_w)
	local wrapped_secs = layout.sections
	local multi_ver = layout.multi_ver
	local content_h = layout.content_h
	local max_view_h = math.max(150, math.min(310, math.floor(scr.y * 0.42)))
	local view_h = math.min(content_h, max_view_h)
	u.max_scroll = math.max(0, content_h - view_h)
	u.scroll = H.clamp(u.scroll or 0, 0, u.max_scroll)

	local is_dl = (u.st == "downloading")
	local is_ready = (u.pending_reload == true) or (u.card_mode == "ready")
	local is_avail = (u.card_mode == "avail") and (not is_ready)
	local extra_h = (is_dl or is_ready) and 28 or 0
	local header_h = 46
	local footer_h = 30
	local h = pad + header_h + 10 + view_h + extra_h + 10 + footer_h + pad

	local px_s, py_s = H.upd_stack_pos(w, h, scr, clk, u.card_opened_at or clk)
	local px = px_s
	local py = math.floor(py_s + (1 - e) * 8)
	u.card_rect = { x = px, y = py, w = w, h = h }
	u.btns = {}

	Render.FilledRect(Vec2(px - 2, py + 3), Vec2(px + w + 2, py + h + 5), Color(0, 0, 0, math.floor(110 * e)), 12, Enum.DrawFlags.RoundCornersAll)
	Render.FilledRect(Vec2(px, py), Vec2(px + w, py + h), Color(15, 16, 20, math.floor(244 * e)), 10, Enum.DrawFlags.RoundCornersAll)
	Render.Rect(Vec2(px, py), Vec2(px + w, py + h), Color(255, 255, 255, math.floor(26 * e)), 10, Enum.DrawFlags.RoundCornersAll, 1)

	local ih = H.img(K.HERO_ICON)
	local ix = px + pad
	local iy = py + pad + 2
	if ih then
		Render.Image(ih, Vec2(ix, iy), Vec2(24, 24), Color(255, 255, 255, math.floor(255 * e)), 5, Enum.DrawFlags.RoundCornersAll, Vec2(0, 0), Vec2(1, 1), 0)
	end

	local tx = ix + 34
	Render.Text(R.font_b, 14, L("esp_upd_card_title"), Vec2(tx, py + pad - 1), Color(242, 244, 248, math.floor(255 * e)))
	local sub_key = "esp_upd_card_sub_cur"
	if u.card_mode == "done" or is_ready then
		sub_key = "esp_upd_card_sub_done"
	elseif is_avail then
		sub_key = "esp_upd_card_sub_avail"
	end
	Render.Text(R.font_n, 12, L(sub_key), Vec2(tx, py + pad + 17), Color(158, 165, 178, math.floor(230 * e)))

	local pill_text = K.VERSION
	local pill_col = Color(ac.r, ac.g, ac.b, math.floor(225 * e))
	local pill_bg = Color(ac.r, ac.g, ac.b, math.floor(38 * e))
	if is_avail or is_dl then
		pill_text = K.VERSION .. " -> " .. tostring(u.latest or K.VERSION)
	elseif is_ready or u.card_mode == "done" then
		pill_text = tostring(u.latest or K.VERSION)
		pill_col = Color(94, 224, 140, math.floor(245 * e))
		pill_bg = Color(94, 224, 140, math.floor(36 * e))
	end
	local psz = H.text_size(R.font_b, 11, pill_text)
	local pw = psz.x + 14
	local ph = 20
	local cx = px + w - pad - 20
	local cy = py + pad + 1
	local pbx = cx - pw - 8
	local pby = cy + 1
	Render.FilledRect(Vec2(pbx, pby), Vec2(pbx + pw, pby + ph), pill_bg, 5, Enum.DrawFlags.RoundCornersAll)
	Render.Text(R.font_b, 11, pill_text, Vec2(pbx + 7, pby + 3), pill_col)

	local xhov = Input.IsCursorInRect(cx, cy, 20, 20)
	u.btns[#u.btns + 1] = { id = "close", x = cx, y = cy, w = 20, h = 20 }
	Render.FilledRect(Vec2(cx, cy), Vec2(cx + 20, cy + 20), Color(255, 255, 255, math.floor((xhov and 30 or 12) * e)), 5, Enum.DrawFlags.RoundCornersAll)
	Render.Text(R.font_b, 11, "X", Vec2(cx + 6, cy + 3), Color(210, 215, 224, math.floor((xhov and 255 or 200) * e)))

	local div_y = py + pad + header_h
	Render.FilledRect(Vec2(px + pad, div_y), Vec2(px + w - pad, div_y + 1), Color(255, 255, 255, math.floor(16 * e)))

	local body_top = div_y + 10
	local body_bot = body_top + view_h
	if (u.max_scroll or 0) > 0 and content_h > 0 then
		local trk_x = px + w - 12
		local trk_y0 = body_top + 2
		local trk_h = math.max(24, view_h - 4)
		local th_h = math.max(24, math.floor(trk_h * (view_h / content_h)))
		local travel = math.max(1, trk_h - th_h)
		if u.sb_drag then
			if Input.IsKeyDown(Enum.ButtonCode.KEY_MOUSE1, true) then
				local _, cur_my = Input.GetCursorPos()
				local new_ty = H.clamp(cur_my - (u.sb_drag.grab or 0), trk_y0, trk_y0 + travel)
				u.scroll = H.clamp(((new_ty - trk_y0) / travel) * u.max_scroll, 0, u.max_scroll)
			else
				u.sb_drag = nil
			end
		end
		local th_y = trk_y0 + math.floor(travel * ((u.scroll or 0) / u.max_scroll))
		u.sb_rect = {
			x = trk_x - 8,
			y = trk_y0 - 4,
			w = 20,
			h = trk_h + 8,
			trk_x = trk_x,
			trk_y0 = trk_y0,
			trk_h = trk_h,
			th_y = th_y,
			th_h = th_h,
			travel = travel,
		}
	else
		u.sb_rect = nil
		u.sb_drag = nil
	end
	local scroll_px = math.floor(u.scroll or 0)
	local base_y = body_top - scroll_px
	local vis_top = scroll_px - 24
	local vis_bot = scroll_px + view_h + 24
	local col_cur_bg = Color(ac.r, ac.g, ac.b, math.floor(38 * e))
	local col_cur_fg = Color(ac.r, ac.g, ac.b, math.floor(240 * e))
	local col_old_bg = Color(255, 255, 255, math.floor(16 * e))
	local col_old_fg = Color(175, 182, 196, math.floor(225 * e))
	local col_rule = Color(255, 255, 255, math.floor(14 * e))
	local col_dot = Color(ac.r, ac.g, ac.b, math.floor(235 * e))
	local col_txt = Color(224, 228, 236, math.floor(245 * e))
	Render.PushClip(Vec2(px + pad, body_top), Vec2(px + w - pad, body_bot), false)
	for s_i = 1, #wrapped_secs do
		local sec = wrapped_secs[s_i]
		if sec.y0 > vis_bot then
			break
		end
		if sec.y1 >= vis_top then
			if multi_ver then
				local sy = base_y + sec.y0
				if sy + 20 >= body_top and sy <= body_bot then
					local vpw = sec.vpw
					local is_cur_v = (s_i == 1)
					Render.FilledRect(Vec2(px + pad, sy), Vec2(px + pad + vpw, sy + 18), is_cur_v and col_cur_bg or col_old_bg, 4, Enum.DrawFlags.RoundCornersAll)
					Render.Text(R.font_b, 11, sec.ver, Vec2(px + pad + 6, sy + 2), is_cur_v and col_cur_fg or col_old_fg)
					Render.FilledRect(Vec2(px + pad + vpw + 8, sy + 9), Vec2(px + w - pad - 10, sy + 10), col_rule)
				end
			end
			local w_bullets = sec.bullets
			for b_i = 1, #w_bullets do
				local b = w_bullets[b_i]
				if b.y0 > vis_bot then
					break
				end
				if b.y1 >= vis_top then
					local by = base_y + b.y0
					Render.FilledCircle(Vec2(px + pad + 4, by + 8), 2.5, col_dot)
					local lines = b.lines
					for j = 1, #lines do
						local ly = by + (j - 1) * 17
						if ly + 17 >= body_top and ly <= body_bot then
							Render.Text(R.font_n, 13, lines[j], Vec2(px + pad + 14, ly), col_txt)
						end
					end
				end
			end
		end
	end
	Render.PopClip()

	if u.sb_rect then
		local sb = u.sb_rect
		local sb_hov = (u.sb_drag ~= nil) or Input.IsCursorInRect(sb.x, sb.y, sb.w, sb.h)
		Render.FilledRect(Vec2(sb.trk_x, sb.trk_y0), Vec2(sb.trk_x + 6, sb.trk_y0 + sb.trk_h), Color(255, 255, 255, math.floor((sb_hov and 28 or 18) * e)), 3, Enum.DrawFlags.RoundCornersAll)
		Render.FilledRect(Vec2(sb.trk_x, sb.th_y), Vec2(sb.trk_x + 6, sb.th_y + sb.th_h), Color(ac.r, ac.g, ac.b, math.floor((sb_hov and 245 or 185) * e)), 3, Enum.DrawFlags.RoundCornersAll)
	end

	local fy_base = body_bot
	if is_dl then
		Render.Text(R.font_n, 12, L("esp_upd_card_dl"), Vec2(px + pad, fy_base), Color(180, 186, 198, math.floor(240 * e)))
		local bar_y = fy_base + 17
		local bar_w = w - pad * 2
		Render.FilledRect(Vec2(px + pad, bar_y), Vec2(px + pad + bar_w, bar_y + 4), Color(255, 255, 255, math.floor(20 * e)), 2, Enum.DrawFlags.RoundCornersAll)
		local seg_w = math.floor(bar_w * 0.35)
		local travel = bar_w - seg_w
		local phase = (clk * 1.4) % 1
		local sx = px + pad + math.floor(travel * phase)
		Render.FilledRect(Vec2(sx, bar_y), Vec2(sx + seg_w, bar_y + 4), Color(ac.r, ac.g, ac.b, math.floor(235 * e)), 2, Enum.DrawFlags.RoundCornersAll)
	elseif is_ready then
		Render.Text(R.font_n, 12, L("esp_upd_card_ready"), Vec2(px + pad, fy_base + 4), Color(94, 224, 140, math.floor(245 * e)))
	end

	local fy = py + h - pad - footer_h
	local inner_w = w - pad * 2
	if is_ready then
		local bw1 = math.floor((inner_w - 8) * 0.6)
		local bw2 = inner_w - 8 - bw1
		H.upd_draw_btn("reload", px + pad, fy, bw1, footer_h, L("esp_upd_btn_reload"), "primary", e, ac)
		H.upd_draw_btn("later", px + pad + bw1 + 8, fy, bw2, footer_h, L("esp_upd_btn_later"), "soft", e, ac)
	elseif is_avail then
		local gap = 6
		local bw3 = math.floor((inner_w - gap * 2) * 0.30)
		local bw2 = math.floor((inner_w - gap * 2) * 0.28)
		local bw1 = inner_w - gap * 2 - bw2 - bw3
		H.upd_draw_btn("update", px + pad, fy, bw1, footer_h, L("esp_upd_btn_update"), "primary", e, ac)
		H.upd_draw_btn("later", px + pad + bw1 + gap, fy, bw2, footer_h, L("esp_upd_btn_later"), "soft", e, ac)
		H.upd_draw_btn("skip", px + pad + bw1 + gap + bw2 + gap, fy, bw3, footer_h, L("esp_upd_btn_skip"), "ghost", e, ac)
	else
		H.upd_draw_btn("ok", px + pad, fy, inner_w, footer_h, L("esp_upd_btn_ok"), "soft", e, ac)
	end
end

function H.upd_on_key(data)
	local u = state.upd
	if not u.card_open or not data then
		return true
	end
	if data.key == Enum.ButtonCode.KEY_ESCAPE and data.event == Enum.EKeyEvent.EKeyEvent_KEY_DOWN then
		if not H.upd_is_top_card(os.clock()) then
			return true
		end
		u.reload_at = nil
		u.force_reload = false
		u.card_open = false
		H.upd_stack_clear()
		u.sb_drag = nil
		return false
	end
	local mx, my = Input.GetCursorPos()
	local r = u.card_rect
	local inside = r and mx >= r.x and mx <= r.x + r.w and my >= r.y and my <= r.y + r.h
	local is_scroll_up = (data.event == Enum.EKeyEvent.EKeyEvent_SCROLL_UP)
		or (data.key == Enum.ButtonCode.KEY_MWHEELUP and data.event == Enum.EKeyEvent.EKeyEvent_KEY_DOWN)
	local is_scroll_down = (data.event == Enum.EKeyEvent.EKeyEvent_SCROLL_DOWN)
		or (data.key == Enum.ButtonCode.KEY_MWHEELDOWN and data.event == Enum.EKeyEvent.EKeyEvent_KEY_DOWN)
	if (is_scroll_up or is_scroll_down) and inside then
		if (u.max_scroll or 0) > 0 then
			local step = is_scroll_up and -42 or 42
			u.scroll = H.clamp((u.scroll or 0) + step, 0, u.max_scroll)
		end
		return false
	end
	if data.event == Enum.EKeyEvent.EKeyEvent_KEY_DOWN and (u.max_scroll or 0) > 0 and (inside or ((not Heroes or type(Heroes.GetLocal) ~= "function" or not Heroes.GetLocal()) and H.upd_is_top_card(os.clock()))) then
		if data.key == Enum.ButtonCode.KEY_UP or data.key == Enum.ButtonCode.KEY_DOWN
			or data.key == Enum.ButtonCode.KEY_PAGEUP or data.key == Enum.ButtonCode.KEY_PAGEDOWN
		then
			local kstep = (data.key == Enum.ButtonCode.KEY_UP) and -34
				or (data.key == Enum.ButtonCode.KEY_DOWN) and 34
				or (data.key == Enum.ButtonCode.KEY_PAGEUP) and -140
				or 140
			u.scroll = H.clamp((u.scroll or 0) + kstep, 0, u.max_scroll)
			return false
		end
	end
	if data.key ~= Enum.ButtonCode.KEY_MOUSE1 then
		return true
	end
	if data.event == Enum.EKeyEvent.EKeyEvent_KEY_DOWN then
		local sb = u.sb_rect
		if sb and (u.max_scroll or 0) > 0 and mx >= sb.x and mx <= sb.x + sb.w and my >= sb.y and my <= sb.y + sb.h then
			if my >= sb.th_y and my <= sb.th_y + sb.th_h then
				u.sb_drag = { grab = my - sb.th_y }
			else
				local new_ty = H.clamp(my - sb.th_h * 0.5, sb.trk_y0, sb.trk_y0 + sb.travel)
				u.scroll = H.clamp(((new_ty - sb.trk_y0) / sb.travel) * u.max_scroll, 0, u.max_scroll)
				u.sb_drag = { grab = sb.th_h * 0.5 }
			end
			u.mouse_down = true
			return false
		end
		if inside then
			u.mouse_down = true
			return false
		end
		return true
	elseif data.event == Enum.EKeyEvent.EKeyEvent_KEY_UP then
		if u.sb_drag then
			u.sb_drag = nil
			u.mouse_down = false
			return false
		end
		if not u.mouse_down and not inside then
			return true
		end
		u.mouse_down = false
		if inside then
			for i = 1, #u.btns do
				local b = u.btns[i]
				if mx >= b.x and mx <= b.x + b.w and my >= b.y and my <= b.y + b.h then
					if b.id == "close" or b.id == "later" or b.id == "ok" then
						u.reload_at = nil
						u.force_reload = false
						u.card_open = false
						H.upd_stack_clear()
					elseif b.id == "skip" then
						if u.latest then
							H.upd_kv_set("upd_skip_ver", u.latest)
						end
						u.reload_at = nil
						u.force_reload = false
						u.card_open = false
						H.upd_stack_clear()
					elseif b.id == "update" then
						if u.latest then
							H.upd_install(u.latest, true)
						end
					elseif b.id == "reload" then
						u.reload_at = nil
						H.upd_dl_mark(false)
						if Engine and type(Engine.ReloadScriptSystem) == "function" then
							H.upd_stack_clear()
							Engine.ReloadScriptSystem()
						end
					end
					break
				end
			end
			return false
		end
	end
	return true
end

if ui.upd_check then
	ui.upd_check:SetCallback(function()
		H.upd_check(true)
	end)
end
if ui.upd_changelog then
	ui.upd_changelog:SetCallback(function()
		local u = state.upd
		if u.card_open then
			u.card_open = false
			H.upd_stack_clear()
			return
		end
		local mode = u.pending_reload and "ready" or ((u.st == "avail") and "avail" or "whatsnew")
		H.upd_open_card(mode)
	end)
end
if ui.upd_reload then
	ui.upd_reload:SetCallback(function()
		state.upd.reload_at = nil
		H.upd_dl_mark(false)
		H.upd_stack_clear()
		if Engine and type(Engine.ReloadScriptSystem) == "function" then
			Engine.ReloadScriptSystem()
		end
	end)
end

local function trace_combo_start(start, now, reason)
	local elapsed = (now - start.at) * 1000
	if not start.order and reason and not start.reason then start.reason = reason end
	if start.order and not start.first_ms then start.first_ms = elapsed end
	if not start.spell and elapsed < 2000 and reason ~= "release" then return end
	H.trace("combo_start", start.spell or start.order or "none", "OBS", start.reason or reason or "ready", now,
		string.format(" first=%s first_ms=%.0f spell_ms=%.0f held_ms=%.0f", start.order or "none", start.first_ms or -1,
			start.spell and elapsed or -1, elapsed))
	state.orders.start = nil
end

function script.OnUpdate()
	local me = Heroes.GetLocal()
	H.sync_hero_binds(me)
	if not cfg.enable or not me or NPC.GetUnitName(me) ~= K.HERO_NAME then
		if state.is_hero_active then H.reset_match_state() end
		state.keys_prev.trade = false
		state.is_hero_active = false
		state.was_in_combo = false
		state.active_mode = nil
		state.auto_action, state.auto_target, state.auto_blocked = nil, nil, nil
		state.keys_prev.combo = false
		state.keys_prev.insec = false
		state.keys_prev.save = false
		state.keys_prev.escape = false
		return
	end
	state.is_hero_active = true
	if not Entity.IsAlive(me) then
		if state.hud.attempt then H.hud_tick(me, GameRules.GetGameTime(), nil) end
		state.trade, state.combo.chain, state.creep_hint = nil, nil, nil
		state.combo.target, state.save.target, state.insec.target = nil, nil, nil
		state.save.shield, state.save.walk_to, state.save.duel_target = nil, nil, nil
		state.keys_prev.trade, state.orders.cancelled = false, false
		state.trade_latched = ui.trade_key:IsDown()
		state.auto_action, state.auto_target = nil, nil
		state.combo.focus = nil
		state.auto_blocked = (cfg.two_keys or cfg.target_mode ~= 1) and ui.combo_key:IsDown() or nil
		state.roll.review, state.roll.mode, state.insec.intercept = nil, nil, nil
		state.orders.last_attack, state.orders.ethereal, state.orders.pop = nil, nil, nil
		state.save.entry, state.save.entered, state.save.grab_x, state.save.grab_y = nil, nil, nil, nil
		state.orders.q_input, state.save.grab_target, state.util.check_interrupt = nil, nil, nil
		state.util.grip_done, state.util.last_channel, state.util.last_revision = nil, nil, nil
		state.orders.idle_move, state.orders.override_at, state.orders.override_why, state.orders.grip_move = nil, nil, nil, nil
		state.orders.item_sent = nil
		state.orders.controls, state.combo.chase, state.combo.align, state.combo.pull = nil, nil, nil, nil
		state.orders.passive, state.orders.combo_priority, state.orders.wait, state.orders.start = nil, nil, nil, nil
		state.orders.last_ready, state.orders.last_charges, state.orders.last_instant = nil, nil, nil
		state.orders.external, state.orders.observed, state.orders.ext_logged, state.orders.urn_until = nil, nil, nil, nil
		state.insec.auto_kick = nil
		state.insec.kidnap, state.insec.manual_f, state.insec.follow = nil, nil, nil
		state.combo.blink, state.combo.blink_entry = nil, nil
		state.combo.e_sent_at, state.combo.e_sent_until, state.combo.close_drop = nil, nil, nil
		state.insec.auto_used, state.insec.align, state.insec.r_before_kick = nil, nil, nil
		state.mag.attempts, state.mag.fresh_stones = nil, nil
		state.was_in_combo = false
		state.active_mode = nil
		state.roll.watching = false
		state.insec.kicked_target = nil
		state.insec.kicked_aghs = false
		state.combo.q_rock_until, state.combo.next_order_at, state.insec.next_order_at = nil, 0, 0
		state.combo.cast_lock_until = 0
		state.insec.cast_lock_until = 0
		state.save.cast_lock_until = 0
		state.save.hole_caster, state.save.hole_at = nil, nil
		state.save.preserve, state.save.manual_pick, state.save.manual_done = nil, nil, nil
		state.save.pressure, state.save.shots = nil, nil
		state.save.skip_tgt, state.save.skip_key, state.save.skip_at = nil, nil, nil
		state.save.watch, state.save.fresh_hook = nil, nil
		state.save.effect, state.save.failed_f, state.save.next_order_at, state.save.failures, state.save.hooks = nil, nil, 0, nil, nil
		state.escape = { next_order_at = 0, cast_lock_until = 0 }
		state.util.cast_lock_until = 0
		state.mag.tracked_n = 0
		for i = 1, #state.mag.tracked do
			if state.mag.tracked[i] then
				state.mag.tracked[i].ent = nil
			end
		end
		state.keys_prev.combo = false
		state.keys_prev.insec = false
		state.keys_prev.save = false
		state.keys_prev.escape = false
		return
	end
	if GameRules.IsPaused() then
		return
	end
	local now = GameRules.GetGameTime()
	if state.last_game_time and (now + 5.0) < state.last_game_time then
		H.reset_match_state()
		state.is_hero_active = true
	end
	state.last_game_time = now
	if cfg.debug_trace and not state.trace.grip_build then
		state.trace.grip_build = true
		H.trace("build", "earth_spirit_pro", "OBS", "focus_save_9", now)
	end
	local srv_tick = (GlobalVars and type(GlobalVars.GetServerTick) == "function") and GlobalVars.GetServerTick() or nil
	local new_sim_tick
	if srv_tick and srv_tick > 0 then
		new_sim_tick = (srv_tick ~= state.last_sim_tick) or (state.last_sim_now == nil) or (now < state.last_sim_now) or ((now - state.last_sim_now) >= 0.04)
	else
		new_sim_tick = (state.last_sim_now == nil) or (now ~= state.last_sim_now)
	end
	if state.save.fresh_hook then
		state.save.fresh_hook = nil
		new_sim_tick = true
	end
	local captured = Input.IsInputCaptured()
	local kp = state.keys_prev
	local combo_held = ui.combo_key:IsDown()
	local combo = not captured and combo_held
	local trade_held = ui.trade_key:IsDown()
	local trade = not captured and trade_held
	local insec = not captured and ui.insec_key:IsDown()
	local save = not captured and ui.save_key:IsDown()
	local escape = not captured and ui.escape_key:IsDown()
	local mode = escape and "ESCAPE" or save and "SAVE" or insec and "INSEC" or trade and "TRADE" or combo and "COMBO" or nil
	local prev_auto = state.auto_action
	if not combo_held then
		state.auto_blocked = nil
	elseif (cfg.two_keys and (captured or escape)) or (prev_auto and (not cfg.two_keys or mode ~= "COMBO"))
		or (state.combo.focus and (mode ~= "COMBO" or cfg.target_mode == 1 or cfg.two_keys ~= state.combo.focus.auto)) then
		state.auto_blocked = true
	end
	local paused_combo = state.auto_blocked and mode == "COMBO"
	if paused_combo then mode = nil end
	if not captured and not trade_held then
		state.trade_latched = false
	elseif (trade_held or state.active_mode == "TRADE") and mode ~= "TRADE" then
		state.trade_latched = true
	end
	local pressed = (escape and not kp.escape) or (save and not kp.save) or (insec and not kp.insec)
		or (trade and not kp.trade and not state.trade_latched) or (combo and not kp.combo and not paused_combo)
	kp.escape, kp.save, kp.insec, kp.trade, kp.combo = escape, save, insec, trade, combo
	local ord = state.orders
	if pressed then
		if escape then ord.q_input = nil end
		ord.cancelled, ord.cancelled_at = false, nil
		ord.last_attack = nil
	end
	if mode == "TRADE" and ord.cancelled then state.trade_latched = true end
	local trade_blocked = mode == "TRADE" and state.trade_latched
	if trade_blocked or ord.cancelled then mode = nil end
	local lock_held = mode == "COMBO" and cfg.target_mode ~= 1
	if not lock_held then state.combo.focus = nil end
	if not combo then state.combo.align = nil end
	if mode ~= "SAVE" then
		state.save.manual_pick, state.save.manual_done, state.save.manual_at = nil, nil, nil
	end
	local via_combo = cfg.two_keys and mode == "COMBO"
	local choosing = via_combo and not prev_auto
	if not via_combo then
		state.auto_action, state.auto_target = nil, nil
	elseif prev_auto then
		mode = prev_auto
	end
	local switched = state.active_mode ~= mode or choosing or (prev_auto ~= nil and not via_combo)
	if mode ~= "ESCAPE" and state.active_mode == "ESCAPE" then
		state.escape.lift, state.escape.turn, state.escape.after, state.escape.peel = nil, nil, nil, nil
	end
	if switched then
		state.insec.auto_kick = nil
		state.insec.kidnap, state.insec.manual_f, state.insec.follow = nil, nil, nil
		state.combo.close_drop = nil
		state.insec.auto_used, state.insec.align, state.insec.r_before_kick = nil, nil, nil
		state.trade, state.combo.chain, state.creep_hint = nil, nil, nil
		state.combo.target, state.save.target, state.insec.target = nil, nil, nil
		if mode ~= "SAVE" or state.active_mode ~= "SAVE" then
			state.save.entry, state.save.entered, state.save.grab_x, state.save.grab_y = nil, nil, nil, nil
			state.save.grab_target = nil
			state.save.shield, state.save.walk_to, state.save.duel_target = nil, nil, nil
		end
		state.insec.kicked_target, state.insec.kicked_aghs = nil, false
		state.roll.review, state.roll.mode, state.insec.intercept = nil, nil, nil
		state.util.peel, state.util.interrupt = nil, nil
		ord.last_attack = nil
	end
	state.frame_now, state.frame_in_update = now, true
	if new_sim_tick or pressed or switched then
		state.frame_heroes, state.cc_at, state.frame_fight = nil, nil, nil
		state.last_sim_tick, state.last_sim_now = srv_tick, now
		if cfg.items_enable then H.track_escape_hp(me, now) end
		if mode or state.roll.watching or state.stones.pending or state.stones.n > 0
			or now < state.stones.scan_at or now - state.stones.scan_at >= 0.12 then
			H.refresh_stones(me, now)
		end
		if state.last_track_time ~= now then
			state.last_track_time = now
			H.update_enemy_tracks(me, now)
		end
		if H.update_selected_ally then H.update_selected_ally(me) end
	end
	if (state.combo.blink or state.combo.blink_entry) and (new_sim_tick or pressed or switched) then
		H.update_fight_blink(me, mode, now)
	end
	local follow_reason, from_mode
	if choosing then
		H.ensure_es_abilities(me)
		local ally = H.auto_save_target(me, now)
		if ally then
			state.auto_action, state.auto_target = "SAVE", ally
		elseif lock_held then
			state.auto_action, state.auto_target = "COMBO", nil
		else
			state.auto_action, state.auto_target = H.auto_offense(me, now)
		end
		mode = state.auto_action
	end
	local focus_pause
	if lock_held and mode ~= "SAVE" and (new_sim_tick or pressed or switched) then
		focus_pause = H.update_combo_focus(me, now, via_combo)
		if via_combo then mode = state.auto_action end
	end
	ord.combo_priority = combo and (mode == "COMBO" or (via_combo and (mode == "INSEC" or mode == "TRADE")))
	local external, tag = H.foreign_busy(me, now)
	local q_busy = H.input_q_busy(now)
	local phase = ord.wait and (new_sim_tick or pressed or switched or state.roll.watching) and H.advance_combo_wait(me, now)
	external = external or q_busy or phase
	if not choosing and not focus_pause and via_combo and not external and new_sim_tick and (mode == "TRADE" or mode == "INSEC") then
		local advance, why = H.review_auto_offense(me, now)
		if advance then
			from_mode, follow_reason = mode, why
			local step = state.insec.auto_kick
			if mode == "INSEC" and step and step.landed and not step.lost and not step.silenced then
				state.insec.follow = step
			end
			state.trade, state.insec.target, state.insec.auto_kick, state.creep_hint = nil, nil, nil, nil
			state.insec.kicked_target, state.insec.kicked_aghs = nil, false
			ord.last_attack = nil
			mode, state.auto_action, state.combo.target = "COMBO", "COMBO", state.auto_target
			switched = true
		end
	end
	state.active_mode, state.was_in_combo = mode, mode == "COMBO"
	if not cfg.debug_trace then
		ord.start = nil
	elseif not ord.combo_priority then
		if ord.start then trace_combo_start(ord.start, now, "release") end
	elseif pressed then
		ord.start = { at = now }
	end
	if not new_sim_tick and not pressed and not switched and not state.roll.watching then
		state.frame_in_update = false
		return
	end
	H.hud_tick(me, now, mode)
	if focus_pause then
		H.hud_hint("W", focus_pause, nil, now)
	else
		local a = state.hud.attempt
		if a and a.hint and a.hint.reason == "target_hidden" then a.hint = nil end
	end
	if cfg.debug_trace and (choosing or follow_reason) then
		local target = state.auto_target
		H.trace("auto", target and Entity.IsEntity(target) and NPC.GetUnitName(target) or "cursor", "OBS", from_mode and (from_mode .. "_to_" .. mode .. "_" .. (follow_reason or "ready")) or mode, now)
	end
	local serial = ord.serial
	if state.roll.watching then H.tick_roll_cast_guard(me, now) end
	local recent_cancel = ord.cancelled and now - (ord.cancelled_at or now) < 0.20
	local move_only = recent_cancel and ord.idle_move and not (mode or combo_held or trade_held or save or insec or escape)
	local manual_cast = ord.override_why == "manual_cast" and ord.override_at and mode ~= "ESCAPE" and not pressed
		and now >= ord.override_at and now - ord.override_at < 0.20
	local blocked = external or captured or paused_combo or trade_blocked or (recent_cancel and not move_only) or manual_cast or focus_pause ~= nil
	if state.save.watch and new_sim_tick then H.watch_save_e(me, now, external or captured or serial ~= ord.serial) end
	local pending = H.interrupt_pending(me, now, mode, blocked or not new_sim_tick or serial ~= ord.serial)
	if ord.grip_move and new_sim_tick then H.resume_grip_move(me, now, blocked or pressed or serial ~= ord.serial) end
	if move_only and not blocked and not pending and new_sim_tick and serial == ord.serial then
		if not (cfg.auto_interrupt and H.tick_utilities(me, now, true)) and serial == ord.serial then H.tick_auto_save(me, now, true) end
	end
	blocked = blocked or pending or move_only
	if ord.start and not ord.start.order and not ord.start.reason then
		local ab = state.ab
		ord.start.reason = (tag and "external_" .. tag) or (q_busy and "input_q") or (phase and "phase")
			or focus_pause or (pending and "interrupt") or (blocked and "input")
			or (state.roll.watching and "roll") or (state.stones.pending and state.stones.pending.retry and "wait_stone")
			or (now < H.max_cast_lock_until() and "cast_lock")
			or (now < state.combo.next_order_at and "next_order") or (H.is_self_channelling(me) and "channel")
			or ((H.is_ab_in_phase(ab.q) or H.is_ab_in_phase(ab.w) or H.is_ab_in_phase(ab.e)
				or H.is_ab_in_phase(ab.f) or H.is_ab_in_phase(ab.r)) and "phase")
			or (H.is_stunned_or_hexed(me) and "disabled") or nil
	end
	if not blocked and (new_sim_tick or pressed or switched) and serial == ord.serial then
		if mode == "ESCAPE" then
			H.tick_escape(me, now)
		elseif mode == "SAVE" then
			H.tick_ally_save(me, now, state.auto_target)
			if state.save.walk_to and serial == ord.serial then H.end_hook_approach(me, now) end
		elseif mode == "INSEC" then
			H.tick_insec(me, now)
		elseif mode == "TRADE" then
			H.tick_trade(me, now)
		elseif mode == "COMBO" then
			if not H.stop_return_attack(me, now) and not H.try_combo_interrupt(me, now)
				and not H.follow_kick(me, now) then H.tick_combo(me, now) end
		elseif new_sim_tick and not H.tick_auto_save(me, now) then
			H.tick_utilities(me, now)
		end
	end
	if new_sim_tick then
		state.block_mag_order = blocked or state.insec.kidnap ~= nil or state.insec.manual_f ~= nil or mode == "ESCAPE" or mode == "SAVE" or mode == "TRADE" or serial ~= ord.serial or state.roll.watching
		H.tick_magnetize_mgr(me, state.was_in_combo, now)
		state.block_mag_order = false
	end
	if new_sim_tick and not blocked then H.tick_manual_assist(me, now) end
	if ord.start then
		trace_combo_start(ord.start, now, not ord.start.order and ((state.combo.target or state.auto_target) and "decision" or "target") or nil)
	end
	H.hud_finish(me, now)
	state.frame_in_update = false
end

function script.OnDraw()
	if not state.is_hero_active then
		H.clear_visual_hits()
		return
	end
	if not cfg.draw_enable then
		H.clear_visual_hits()
		return
	end
	if cfg.hide_under_menu and Menu.Opened() then
		H.clear_visual_hits()
		return
	end
	H.draw_visuals()
end

function script.OnFrame()
	H.refresh_neutral_tips()
	H.upd_draw_card()
end

function script.OnPrepareUnitOrders(data)
	return H.on_prepare_unit_orders(data)
end

function script.OnProjectile(data)
	if not cfg.enable or not state.is_hero_active or (GameRules and GameRules.IsPaused and GameRules.IsPaused()) or not data or data.isAttack ~= true then return end
	local src, dst = data.source, data.target
	if not src or not Entity.IsEntity(src) then return end
	if cfg.items_enable and dst and Entity.IsEntity(dst) and (Entity.IsHero(src) or dst == Heroes.GetLocal()) then
		H.escape_shot(src, dst, data, GameRules.GetGameTime())
	end
	if not Entity.IsHero(src) then return end
	local s = state.save
	local shot = s.shots and s.shots[src]
	if not dst or not Entity.IsEntity(dst) or not Entity.IsHero(dst) then
		if shot then s.shots[src] = nil end
		return
	end
	local me = Heroes.GetLocal()
	if not me or not Entity.IsEntity(me) or not Entity.IsAlive(me) then return end
	local team = Entity.GetTeamNum(me)
	if dst == me or not H.is_valid_enemy_hero(src, team) or Entity.GetTeamNum(dst) ~= team
		or not Entity.IsAlive(dst) or Entity.IsDormant(dst) or NPC.IsIllusion(dst) then
		if shot then s.shots[src] = nil end
		return
	end
	if not shot then
		s.shots = s.shots or {}
		shot = {}
		s.shots[src] = shot
	end
	shot.ally, shot.at = dst, GameRules.GetGameTime()
end

function script.OnModifierCreate(unit, mod)
	if not state.is_hero_active or not mod or not unit or not Entity.IsEntity(unit) or not Entity.IsHero(unit) then return end
	if Modifier.GetName(mod) ~= "modifier_pudge_meat_hook" then return end
	local me = Heroes.GetLocal()
	if me and unit ~= me and Entity.GetTeamNum(unit) == Entity.GetTeamNum(me) then state.save.fresh_hook = true end
end

function script.OnParticleCreate(data)
	if not state.is_hero_active then
		return
	end
	H.on_particle_create(data)
end

function script.OnParticleUpdate(data)
	if not state.is_hero_active then
		return
	end
	H.on_particle_update(data)
end

function script.OnParticleUpdateFallback(data)
	if not state.is_hero_active then
		return
	end
	H.on_particle_update_fallback(data)
end

function script.OnParticleUpdateEntity(data)
	if not state.is_hero_active then
		return
	end
	H.on_particle_update_entity(data)
end

function script.OnParticleDestroy(data)
	if not state.is_hero_active then
		return
	end
	H.on_particle_destroy(data)
end

function script.OnUpdateEx()
	H.upd_tick()
end

function script.OnKeyEvent(data)
	if data and data.key == Enum.ButtonCode.KEY_MOUSE1 and R.vis_press then
		return H.on_vis_key(data)
	end
	if not H.upd_on_key(data) then
		return false
	end
	if not H.on_vis_key(data) then
		return false
	end
	if state.is_hero_active and data and (data.event == Enum.EKeyEvent.EKeyEvent_KEY_DOWN or data.event == Enum.EKeyEvent.EKeyEvent_KEY_UP) and not Input.IsInputCaptured() then
		state.last_user_input_at = GameRules.GetGameTime()
	end
	return true
end

function script.OnUnitInventoryUpdated(data)
	H.on_unit_inventory_updated(data)
end

function script.OnGameEnd()
	H.reset_match_state()
end

function script.OnScriptsLoaded()
	H.upd_dedup_on_load()
	H.upd_refresh_ui()
	H.sync_cfg()
end

return script
