--[[
     ~ Overthrow Abuse
     ~ exploits client-trusted PlayerID in Overthrow 3.0 custom events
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
		ota_group_vote = "Kick and control",
		ota_group_tools = "Cosmetics and intel",
		ota_enable = "Enable",
		ota_target = "Target",
		ota_target_none = "No players",
		ota_kick = "Start kick vote",
		ota_tip_kick = "Requires 60 seconds of match time. Disabled on ot3_gardens_duo and ot3_necropolis_ffa.",
		ota_abort = "Abort current vote",
		ota_clear_help = "Clear disable help",
		ota_tip_clear_help = "Clears the target's protection against your Toss, Dismember, Force Staff and other disable-help abilities.",
		ota_reroll_count = "Rerolls to burn",
		ota_reroll = "Burn target's rerolls",
		ota_rank = "Hero rank",
		ota_rank_bronze = "Bronze",
		ota_rank_silver = "Silver",
		ota_rank_gold = "Gold",
		ota_rank_platinum = "Platinum",
		ota_rank_master = "Master",
		ota_rank_grandmaster = "Grandmaster",
		ota_rank_apply = "Apply rank",
		ota_modifier = "Ping modifier",
		ota_mod_bh = "Bounty Hunter Track",
		ota_mod_sb = "Spirit Breaker Charge",
		ota_ping = "Leak ping",
		ota_tip_ping = "Reveals remaining Track or Charge of Darkness time to your team if the target has the modifier.",
		ota_guild = "Recolor guild tags",
		ota_tip_guild = "The server accepts colors only from the first client in the match.",
		ota_key_kick = "Kick hotkey",
		ota_bind_kick = "Overthrow Abuse: kick vote",
		ota_gear_extra = "Extra",
		ota_debug = "Debug log",
	},
	ru = {
		ota_group_vote = "Голосование и влияние",
		ota_group_tools = "Косметика и разведка",
		ota_enable = "Включить",
		ota_target = "Цель",
		ota_target_none = "Нет игроков",
		ota_kick = "Запустить голосование",
		ota_tip_kick = "Требует 60 секунд с начала матча. На ot3_gardens_duo и ot3_necropolis_ffa голосование отключено сервером.",
		ota_abort = "Сорвать текущее голосование",
		ota_clear_help = "Снять disable help с цели",
		ota_tip_clear_help = "Снимает защиту цели от ваших Toss, Dismember, Force Staff и других способностей из списка disable help.",
		ota_reroll_count = "Сколько рероллов сжечь",
		ota_reroll = "Сжечь рероллы цели",
		ota_rank = "Ранг героя",
		ota_rank_bronze = "Бронза",
		ota_rank_silver = "Серебро",
		ota_rank_gold = "Золото",
		ota_rank_platinum = "Платина",
		ota_rank_master = "Мастер",
		ota_rank_grandmaster = "Грандмастер",
		ota_rank_apply = "Выдать ранг",
		ota_modifier = "Модификатор для пинга",
		ota_mod_bh = "Bounty Hunter Track",
		ota_mod_sb = "Spirit Breaker Charge",
		ota_ping = "Пинг с утечкой",
		ota_tip_ping = "Показывает команде остаток Track или Charge of Darkness, если модификатор есть на цели.",
		ota_guild = "Перекрасить теги гильдий",
		ota_tip_guild = "Сервер принимает цвета только от первого клиента за матч.",
		ota_key_kick = "Клавиша голосования",
		ota_bind_kick = "Overthrow Abuse: голосование",
		ota_gear_extra = "Дополнительно",
		ota_debug = "Лог отладки",
	},
})

local UI = localization.WrapLibrary(Menu)
local L = localization.Get

local K = {
	REFRESH_INTERVAL = 1.0,
	KICK_REASON = "feeding",
	REPORT_PLAYER_IDS = { 0, 1, 2, 3, 4, 5 },
	GUILD_COLOR = "#ffd700ff",
	PING_MODIFIERS = {
		"modifier_bounty_hunter_track",
		"modifier_spirit_breaker_charge_of_darkness_target",
	},
}

local ui = {}
local refresh_disabled

local state = {
	targets = {},
	local_id = nil,
	last_refresh = -1000,
	kick_serial = 0,
}

local function encode_string(value)
	local text = tostring(value)
	text = text:gsub("\\", "\\\\"):gsub('"', '\\"'):gsub("\n", "\\n"):gsub("\r", "\\r"):gsub("\t", "\\t")
	return '"' .. text .. '"'
end

local function encode_value(value)
	local value_type = type(value)
	if value_type == "number" then
		if value ~= value or value == math.huge or value == -math.huge then
			return "0"
		end
		return tostring(value)
	end
	if value_type == "boolean" then
		return value and "true" or "false"
	end
	if value_type == "string" then
		return encode_string(value)
	end
	if value_type == "table" then
		local count = 0
		local is_array = true
		for key in pairs(value) do
			count = count + 1
			if type(key) ~= "number" then
				is_array = false
				break
			end
		end
		local parts = {}
		if is_array and count > 0 then
			for index = 1, count do
				parts[index] = encode_value(value[index])
			end
			return "[" .. table.concat(parts, ",") .. "]"
		end
		for key, item in pairs(value) do
			parts[#parts + 1] = encode_string(tostring(key)) .. ":" .. encode_value(item)
		end
		return "{" .. table.concat(parts, ",") .. "}"
	end
	return "null"
end

local function log(text)
	if ui.debug and ui.debug:Get() then
		Log.Write("[Overthrow Abuse] " .. text)
	end
end

local function event_call(name, payload)
	return "GameEvents.SendCustomGameEventToServer(" .. encode_string(name) .. "," .. encode_value(payload or {}) .. ");"
end

local function send_events(events)
	local calls = {}
	for index = 1, #events do
		local event = events[index]
		calls[index] = event_call(event[1], event[2])
	end
	local ok = Engine.RunScript("(function(){" .. table.concat(calls, "\n") .. "})();")
	if ok then
		log("sent " .. #events .. " event(s)")
	end
	return ok
end

local function send_event(name, payload)
	return send_events({ { name, payload } })
end

local function make_entry(player)
	local player_id = Player.GetPlayerID(player)
	if not player_id or player_id < 0 then
		return nil
	end
	local name = Player.GetName(player) or "?"
	local hero = Player.GetAssignedHero(player)
	local team = nil
	if hero then
		team = Entity.GetTeamNum(hero)
	else
		team = Entity.GetTeamNum(player)
	end
	return {
		id = player_id,
		name = name,
		team = team,
		player = player,
		hero = hero,
	}
end

local function collect_targets()
	local list = {}
	local seen = {}
	for _, player in ipairs(Players.GetAll() or {}) do
		local entry = make_entry(player)
		if entry and not seen[entry.id] then
			seen[entry.id] = true
			list[#list + 1] = entry
		end
	end
	local local_player = Players.GetLocal()
	if local_player then
		state.local_id = Player.GetPlayerID(local_player)
		local entry = make_entry(local_player)
		if entry and not seen[entry.id] then
			seen[entry.id] = true
			list[#list + 1] = entry
		end
	else
		state.local_id = nil
	end
	table.sort(list, function(left, right)
		return left.id < right.id
	end)
	return list
end

local function targets_same(left, right)
	if #left ~= #right then
		return false
	end
	for index = 1, #left do
		local a = left[index]
		local b = right[index]
		if a.id ~= b.id or a.name ~= b.name or a.team ~= b.team then
			return false
		end
	end
	return true
end

local function refresh_targets()
	local new_targets = {}
	if Engine.IsInGame() then
		new_targets = collect_targets()
	end
	if targets_same(state.targets, new_targets) then
		return false
	end
	local previous_id = nil
	if ui.target and #state.targets > 0 then
		local entry = state.targets[ui.target:Get() + 1]
		previous_id = entry and entry.id or nil
	end
	state.targets = new_targets
	local labels = {}
	local default_index = 0
	if #new_targets == 0 then
		labels[1] = L("ota_target_none")
	else
		for index, entry in ipairs(new_targets) do
			local label = "#" .. entry.id .. " " .. entry.name
			if entry.id == state.local_id then
				label = label .. " *"
			end
			labels[index] = label
			if entry.id == previous_id then
				default_index = index - 1
			end
		end
	end
	if ui.target then
		ui.target:Update(labels, default_index)
	end
	if refresh_disabled then
		refresh_disabled()
	end
	return true
end

local function action_ready()
	return ui.enable:Get() and Engine.IsInGame()
end

local function selected_entry()
	if not ui.target or #state.targets == 0 then
		return nil
	end
	return state.targets[ui.target:Get() + 1]
end

local function pick_initiator(target)
	local candidates = {}
	for _, entry in ipairs(state.targets) do
		if entry.id ~= target.id and (target.team == nil or entry.team == target.team) then
			candidates[#candidates + 1] = entry.id
		end
	end
	if #candidates == 0 then
		return nil
	end
	state.kick_serial = state.kick_serial + 1
	return candidates[(state.kick_serial % #candidates) + 1]
end

local function action_kick()
	if not action_ready() then
		return
	end
	local target = selected_entry()
	if not target then
		return
	end
	local initiator_id = pick_initiator(target)
	if not initiator_id then
		return
	end
	local events = {
		{ "voting_for_kick:kick_player", { PlayerID = initiator_id, target_id = target.id } },
		{ "voting_to_kick:reason_picked", { PlayerID = initiator_id, reason = K.KICK_REASON } },
	}
	for _, entry in ipairs(state.targets) do
		if entry.id ~= target.id then
			events[#events + 1] = { "voting_to_kick:vote_yes", { PlayerID = entry.id } }
		end
	end
	send_events(events)
	log("kick vote target=" .. target.id .. " initiator=" .. initiator_id)
end

local function action_abort()
	if not action_ready() then
		return
	end
	local events = {}
	for _, player_id in ipairs(K.REPORT_PLAYER_IDS) do
		events[#events + 1] = { "voting_to_kick:report", { PlayerID = player_id } }
	end
	send_events(events)
	log("abort reports sent")
end

local function action_clear_help()
	if not action_ready() then
		return
	end
	local target = selected_entry()
	if not target or not state.local_id or target.id == state.local_id then
		return
	end
	send_event("set_disable_help", {
		PlayerID = target.id,
		to = state.local_id,
		disable = 0,
	})
	log("disable help cleared for target=" .. target.id)
end

local function action_reroll()
	if not action_ready() then
		return
	end
	local target = selected_entry()
	if not target then
		return
	end
	local events = {}
	for _ = 1, ui.reroll_count:Get() do
		events[#events + 1] = { "Upgrades:reroll", { PlayerID = target.id } }
	end
	send_events(events)
	log("rerolls sent for target=" .. target.id)
end

local function action_rank()
	if not action_ready() then
		return
	end
	local target = selected_entry()
	if not target then
		return
	end
	send_event("custom_chat:update_hero_rank", {
		PlayerID = target.id,
		hero_rank = ui.rank:Get(),
	})
	log("hero rank sent for target=" .. target.id)
end

local function action_ping()
	if not action_ready() then
		return
	end
	local target = selected_entry()
	if not target or not target.player or not state.local_id then
		return
	end
	local hero = Player.GetAssignedHero(target.player)
	if not hero then
		return
	end
	local modifier_name = K.PING_MODIFIERS[ui.modifier:Get() + 1]
	if not modifier_name then
		return
	end
	send_event("PingModifeirs:ping", {
		PlayerID = state.local_id,
		target_entity = Entity.GetIndex(hero),
		modifier_name = modifier_name,
	})
	log("ping sent for target=" .. target.id)
end

local function action_guild()
	if not action_ready() then
		return
	end
	local colors = {}
	for player_id = 0, 24 do
		colors[tostring(player_id)] = K.GUILD_COLOR
	end
	send_event("custom_chat:update_guild_tag_colors", { colors = colors })
	log("guild tag colors sent")
end

do
	local tab = UI.Create("Scripts", "Scripts", "Overthrow Abuse")
	tab:Icon("\u{f0e7}")

	local page = tab:Create("Main")
	local vote_group = page:Create("ota_group_vote", Enum.GroupSide.Left)
	local tools_group = page:Create("ota_group_tools", Enum.GroupSide.Right)

	ui.enable = vote_group:Switch("ota_enable", false, "\u{f011}")
	local gear = ui.enable:Gear("ota_gear_extra")
	ui.debug = gear:Switch("ota_debug", false, "\u{f188}")

	ui.target = vote_group:Combo("ota_target", { "ota_target_none" }, 0)
	ui.target:Icon("\u{f0c0}")

	ui.kick = vote_group:Button("ota_kick", action_kick)
	ui.kick:Icon("\u{f1ce}")
	ui.kick:ToolTip("ota_tip_kick")

	ui.key_kick = vote_group:Bind("ota_key_kick", Enum.ButtonCode.KEY_NONE, "\u{f11c}")

	ui.abort = vote_group:Button("ota_abort", action_abort)
	ui.abort:Icon("\u{f00d}")

	ui.clear_help = vote_group:Button("ota_clear_help", action_clear_help)
	ui.clear_help:Icon("\u{f0f3}")
	ui.clear_help:ToolTip("ota_tip_clear_help")

	ui.reroll_count = vote_group:Slider("ota_reroll_count", 1, 10, 5, "%d")
	ui.reroll_count:Icon("\u{f021}")

	ui.reroll = vote_group:Button("ota_reroll", action_reroll)
	ui.reroll:Icon("\u{f021}")

	ui.rank = tools_group:Combo("ota_rank", {
		"ota_rank_bronze",
		"ota_rank_silver",
		"ota_rank_gold",
		"ota_rank_platinum",
		"ota_rank_master",
		"ota_rank_grandmaster",
	}, 0)
	ui.rank:Icon("\u{f091}")

	ui.rank_button = tools_group:Button("ota_rank_apply", action_rank)
	ui.rank_button:Icon("\u{f091}")

	ui.modifier = tools_group:Combo("ota_modifier", { "ota_mod_bh", "ota_mod_sb" }, 0)
	ui.modifier:Icon("\u{f1ce}")

	ui.ping = tools_group:Button("ota_ping", action_ping)
	ui.ping:Icon("\u{f05a}")
	ui.ping:ToolTip("ota_tip_ping")

	ui.guild = tools_group:Button("ota_guild", action_guild)
	ui.guild:Icon("\u{f043}")
	ui.guild:ToolTip("ota_tip_guild")
end

local function refresh_bind_name()
	ui.key_kick:Properties(L("ota_bind_kick"))
end

refresh_bind_name()

local language = Menu.Find("SettingsHidden", "", "", "", "Main", "Language")
if language then
	language:SetCallback(refresh_bind_name)
end

refresh_disabled = function()
	local on = ui.enable:Get()
	local active = on and Engine.IsInGame()
	local has_target = active and #state.targets > 0
	ui.debug:Disabled(not on)
	ui.target:Disabled(not active)
	ui.kick:Disabled(not has_target)
	ui.key_kick:Disabled(not has_target)
	ui.abort:Disabled(not active)
	ui.clear_help:Disabled(not has_target)
	ui.reroll_count:Disabled(not has_target)
	ui.reroll:Disabled(not has_target)
	ui.rank:Disabled(not has_target)
	ui.rank_button:Disabled(not has_target)
	ui.modifier:Disabled(not has_target)
	ui.ping:Disabled(not has_target)
	ui.guild:Disabled(not active)
end

local function on_enable_change()
	refresh_disabled()
	if ui.enable:Get() then
		refresh_targets()
	end
end

ui.enable:SetCallback(on_enable_change, true)

local script = {}

function script.OnUpdate()
	if not ui.enable:Get() or not Engine.IsInGame() then
		return
	end
	local now = GameRules.GetGameTime()
	if now - state.last_refresh >= K.REFRESH_INTERVAL then
		state.last_refresh = now
		refresh_targets()
	end
	if ui.key_kick:IsPressed() and not Input.IsInputCaptured() then
		action_kick()
	end
end

function script.OnGameEnd()
	state.targets = {}
	state.last_refresh = -K.REFRESH_INTERVAL
	state.kick_serial = 0
	if ui.target then
		ui.target:Update({ L("ota_target_none") }, 0)
	end
	refresh_disabled()
end

return script
