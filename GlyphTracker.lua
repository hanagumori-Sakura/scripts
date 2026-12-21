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
		gt_group_main = "Glyph Tracker",
		gt_group_extra = "Display",
		gt_enable = "Enable",
		gt_enable_tip = "Show which teammate used your team's glyph\nHides your own clicks and enemy glyphs",
		gt_gear_extra = "Diagnostics",
		gt_debug = "Log glyph events",
		gt_debug_tip = "Write raw glyph, order, command and net packet stats\nto debug.log when a teammate glyph fires",
		gt_estimate = "Allow one tick of delay",
		gt_estimate_tip = "Also accept a direct glyph order one tick away\nOnly if there is a single teammate",
		gt_cmd_fallback = "Match by command counter",
		gt_cmd_fallback_tip = "In live matches where order packets are hidden,\nmatch teammates whose commands_issued jumped on the glyph tick",
		gt_key = "Hold for history",
		gt_key_tip = "Show the last eight glyph uses with match times",
		gt_bind_name = "Glyph history",
		gt_notify = "Show notifications",
		gt_notify_tip = "Show who used your team's glyph",
		gt_show_unknown = "Show unresolved glyphs",
		gt_show_unknown_tip = "Display a pill when author cannot be matched\nor multiple teammates issued orders together",
		gt_gear_look = "Appearance",
		gt_icon = "Hero icon",
		gt_scale = "Size",
		gt_x = "Horizontal position",
		gt_y = "Offset from top",
		gt_blur = "Blur background",
		gt_duration = "Duration in seconds",
		gt_glyph = "Glyph",
		gt_empty = "No teammate glyphs yet",
		gt_unknown = "Unknown",
		gt_candidates = "Possible: ",
	},
	ru = {
		gt_group_main = "Основное",
		gt_group_extra = "Отображение",
		gt_enable = "Включить",
		gt_enable_tip = "Показывает, кто из союзников нажал глиф\nТвои нажатия и глифы врагов скрыты",
		gt_gear_extra = "Диагностика",
		gt_debug = "Запись в лог",
		gt_debug_tip = "Пишет в debug.log сырые события глифа,\nприказы, commands_issued и ID сетевых пакетов",
		gt_estimate = "Допуск в один тик",
		gt_estimate_tip = "Учитывать прямой приказ на глиф на тик раньше или позже,\nесли его отдал только один союзник",
		gt_cmd_fallback = "Поиск по счетчику приказов",
		gt_cmd_fallback_tip = "В живом матче сервер не шлет чужие приказы 547.\nСопоставляет союзников по росту commands_issued в момент глифа",
		gt_key = "История при удержании",
		gt_key_tip = "Показывает время последних восьми глифов",
		gt_bind_name = "История глифов",
		gt_notify = "Показывать уведомления",
		gt_notify_tip = "Показывает имя союзника, нажавшего глиф",
		gt_show_unknown = "Показывать спорные глифы",
		gt_show_unknown_tip = "Выводить плашку, если автор не определен\nили несколько союзников нажали приказ одновременно",
		gt_gear_look = "Оформление",
		gt_icon = "Иконка героя",
		gt_scale = "Размер",
		gt_x = "Положение по горизонтали",
		gt_y = "Отступ сверху",
		gt_blur = "Размытие фона",
		gt_duration = "Длительность в секундах",
		gt_glyph = "Глиф",
		gt_empty = "Глифы союзников еще не фиксировались",
		gt_unknown = "Не определен",
		gt_candidates = "Возможные: ",
	},
})

local UI = localization.WrapLibrary(Menu)
local L = localization.Get
local ui, script = {}, {}
local state = {}
local K = {
	GLYPH = Enum.DotaChatMessage.CHAT_MESSAGE_GLYPH_USED,
	ORDER = Enum.UnitOrder.DOTA_UNIT_ORDER_GLYPH,
	RADIANT = Enum.TeamNum.TEAM_RADIANT,
	DIRE = Enum.TeamNum.TEAM_DIRE,
	CHAT_MESSAGE = 466,
	ORDER_MESSAGE = 547,
	SELF_WINDOW = 0.75,
	SETTLE = 0.15,
	CMD_BEFORE = 0.35,
	CMD_AFTER = 0.15,
	CMD_KEEP = 2.0,
	NET_KEEP = 1.5,
	CD_JUMP = 10.0,
	CMD_LIMIT = 96,
	NET_LIMIT = 64,
	PROBE_DELAY = 30,
	LIMIT = 8,
	SHIELD = "\u{f3ed}",
}

local function reset()
	state.history, state.images, state.orders, state.errors = {}, {}, {}, {}
	state.cmd_prev, state.cmd_events, state.cmd_buf, state.net_recent = {}, {}, {}, {}
	state.last, state.pending, state.self_time, state.unresolved, state.error = nil, nil, nil, nil, nil
	state.last_cd, state.last_cmd_tick, state.last_chat_raw = nil, nil, nil
	state.chat, state.packets, state.decoded = 0, 0, 0
	state.net_seen = false
	state.probe_at, state.started, state.probed = nil, false, false
end

reset()
do
	local tab = UI.Create("Scripts", "Scripts", "Glyph Tracker")
	tab:Icon(K.SHIELD)
	local page = tab:Create("Settings")
	local main = page:Create("gt_group_main", Enum.GroupSide.Left)
	local display = page:Create("gt_group_extra", Enum.GroupSide.Right)
	ui.enable = main:Switch("gt_enable", true, "\u{f011}")
	ui.enable:ToolTip("gt_enable_tip")
	local extra = ui.enable:Gear("gt_gear_extra")
	ui.debug = extra:Switch("gt_debug", true, "\u{f188}")
	ui.debug:ToolTip("gt_debug_tip")
	ui.cmd_fallback = main:Switch("gt_cmd_fallback", true, "\u{f0ae}")
	ui.cmd_fallback:ToolTip("gt_cmd_fallback_tip")
	ui.estimate = main:Switch("gt_estimate", false, "\u{f017}")
	ui.estimate:ToolTip("gt_estimate_tip")
	ui.key = main:Bind("gt_key", Enum.ButtonCode.KEY_NONE, "\u{f11c}")
	ui.key:Properties(L("gt_bind_name"))
	ui.key:ToolTip("gt_key_tip")
	ui.notify = display:Switch("gt_notify", true, "\u{f0f3}")
	ui.notify:ToolTip("gt_notify_tip")
	local look = ui.notify:Gear("gt_gear_look")
	ui.icon = look:Switch("gt_icon", true, "\u{f03e}")
	ui.blur = look:Switch("gt_blur", true, "\u{f042}")
	ui.scale = look:Slider("gt_scale", 80, 160, 100, "%d%%")
	ui.scale:Icon("\u{f065}")
	ui.x = look:Slider("gt_x", 0, 100, 50, "%d%%")
	ui.x:Icon("\u{f337}")
	ui.y = look:Slider("gt_y", 0, 600, 110, "%d px")
	ui.y:Icon("\u{f338}")
	ui.show_unknown = display:Switch("gt_show_unknown", true, "\u{f059}")
	ui.show_unknown:ToolTip("gt_show_unknown_tip")
	ui.duration = display:Slider("gt_duration", 2, 15, 6, "%d")
	ui.duration:Icon("\u{f017}")

	local function refresh()
		local off = not ui.enable:Get()
		if off then reset() end
		ui.debug:Disabled(off)
		ui.cmd_fallback:Disabled(off)
		ui.estimate:Disabled(off)
		ui.key:Disabled(off)
		ui.notify:Disabled(off)
		ui.show_unknown:Disabled(off or not ui.notify:Get())
		ui.duration:Disabled(off or not ui.notify:Get())
		ui.icon:Disabled(off)
		ui.blur:Disabled(off)
		ui.scale:Disabled(off)
		ui.x:Disabled(off)
		ui.y:Disabled(off)
	end
	ui.enable:SetCallback(refresh, true)
	ui.notify:SetCallback(refresh)
end

local function log(text)
	if ui.debug:Get() then Log.Write("[GlyphTracker] " .. text) end
end

do
	local ok_pb, pb = pcall(require, "protobuf")
	local ok_json, json = pcall(require, "assets.JSON")
	if ok_pb and ok_json and type(pb) == "table" and type(json) == "table"
		and type(pb.decodeToJSONfromObject) == "function" and type(json.decode) == "function" then
		state.protobuf, state.json = pb, json
	end
end

function script.OnScriptsLoaded()
	if ui.enable:Get() then
		log("loaded v5 live_cmd_fallback decoder=" .. tostring(state.protobuf ~= nil))
	end
end

local function local_side()
	if not Engine.IsInGame() then return end
	local phase = GameRules.GetGameState()
	if phase ~= Enum.GameState.DOTA_GAMERULES_STATE_GAME_IN_PROGRESS
		and phase ~= Enum.GameState.DOTA_GAMERULES_STATE_PRE_GAME then return end
	local player = Players.GetLocal()
	if not player then return end
	local id = Player.GetPlayerID(player)
	local hero = Player.GetAssignedHero(player)
	if id < 0 or not hero or Hero.GetPlayerID(hero) ~= id then return end
	local team = Entity.GetTeamNum(hero)
	if team == K.RADIANT or team == K.DIRE then return team, id end
end

local function report_error(kind, err)
	if state.errors[kind] == nil then
		state.errors[kind] = true
		log(kind .. " error " .. tostring(err))
	end
end

local function identify(entry, player)
	local hero = Player.GetAssignedHero(player)
	local unit = hero and NPC.GetUnitName(hero)
	if unit and unit ~= "" and unit ~= "Unknown" then entry.unit = unit end
	local name = (Player.GetName(player) or ""):gsub("%c", " ")
	local title = entry.unit and GameLocalizer.FindNPC(entry.unit)
	if title and title ~= "" and title ~= entry.unit then
		name = name ~= "" and (title .. " (" .. name .. ")") or title
	end
	if name ~= "" then entry.name = name end
end

local function short_hero_name(player)
	local hero = Player.GetAssignedHero(player)
	local unit = hero and NPC.GetUnitName(hero)
	local title = unit and unit ~= "" and unit ~= "Unknown" and GameLocalizer.FindNPC(unit)
	if title and title ~= "" and title ~= unit then return title end
	local name = (Player.GetName(player) or ""):gsub("%c", " ")
	if name ~= "" then return name end
	return "ID " .. tostring(Player.GetPlayerID(player))
end

local function find_teammate(player_id, team, me)
	if player_id == nil or player_id < 0 or player_id == me then return end
	for _, player in ipairs(Players.GetAll()) do
		if Player.GetPlayerID(player) == player_id then
			local hero = Player.GetAssignedHero(player)
			if hero and Entity.GetTeamNum(hero) == team and Hero.GetPlayerID(hero) == player_id then
				return player
			end
			return
		end
	end
end

local function team_glyph_cd(team)
	return team == K.RADIANT and GameRules.GetGoodGlyphCD() or GameRules.GetBadGlyphCD()
end

local function push_history(entry)
	table.insert(state.history, 1, entry)
	if #state.history > K.LIMIT then table.remove(state.history) end
end

local function note_order(player, source)
	local team, me = local_side()
	if not team then return end
	local now = GameRules.GetGameTime()
	local id = player and Player.GetPlayerID(player) or -1
	if id == me then
		state.self_time = now
		return
	end
	if id < 0 then
		state.unresolved = now
		return
	end
	local hero = Player.GetAssignedHero(player)
	if not hero then
		state.unresolved = now
		return
	end
	if Entity.GetTeamNum(hero) ~= team then return end
	local tick = GlobalVars.GetServerTick()
	table.insert(state.orders, { id = id, time = now, tick = tick, source = source, team = team })
	if #state.orders > 32 then table.remove(state.orders, 1) end
	log(string.format("t=%.3f ALLY_ORDER source=%s player=%d tick=%s", now, source, id, tostring(tick)))
end

function script.OnPrepareUnitOrders(data)
	if data.order == K.ORDER and ui.enable:Get() then
		local ok, err = pcall(note_order, data.player, "prepare")
		if not ok then report_error("PREPARE", err) end
	end
	return true
end

local function receive_order(object)
	if not state.protobuf or not state.json then return end
	local data = state.json:decode(state.protobuf.decodeToJSONfromObject(object))
	if type(data) ~= "table" then error("missing order data") end
	local order = tonumber(data.order_type or data.orderType)
	if not order then return end
	state.decoded = state.decoded + 1
	if order ~= K.ORDER then return end
	local index = tonumber(data.entindex)
	local controller = index and index > 0 and Entity.Get(index)
	if controller and Entity.IsPlayer(controller) then
		note_order(controller, "547")
	else
		state.unresolved = GameRules.GetGameTime()
		log("UNRESOLVED controller=" .. tostring(index))
	end
end

function script.OnPostReceivedNetMessage(msg)
	if not state.net_seen then state.net_seen = true end
	if not ui.enable:Get() then return true end
	if ui.debug:Get() then
		local now = GameRules.GetGameTime()
		table.insert(state.net_recent, { id = msg.message_id, time = now, tick = GlobalVars.GetServerTick() })
		if #state.net_recent > K.NET_LIMIT then table.remove(state.net_recent, 1) end
	end
	if msg.message_id ~= K.CHAT_MESSAGE and msg.message_id ~= K.ORDER_MESSAGE then return true end
	if msg.message_id == K.CHAT_MESSAGE then
		state.chat = state.chat + 1
	elseif msg.message_id == K.ORDER_MESSAGE then
		state.packets = state.packets + 1
		local ok, err = pcall(receive_order, msg.msg_object)
		if not ok then report_error("DECODE", err) end
	end
	return true
end

local function glyph_event(team, trigger, raw)
	local my_team, me = local_side()
	if not my_team or team ~= my_team then return end
	local now, tick = GameRules.GetGameTime(), GlobalVars.GetServerTick()
	if state.last and now >= state.last and now - state.last < K.SETTLE then return end
	state.last = now
	state.last_chat_raw = raw
	local t = math.floor(GameRules.GetDOTATime(false, true))
	state.pending = {
		time = now, tick = tick, team = team, me = me, trigger = trigger or "chat",
		clock = string.format("%s%02d:%02d", t < 0 and "-" or "", math.abs(t) // 60, math.abs(t) % 60),
	}
end

function script.OnChatEvent(data)
	if data.type == K.GLYPH and ui.enable:Get() then
		local raw = string.format("t=%s v=%s,%s,%s p=%s,%s,%s,%s,%s,%s",
			tostring(data.type), tostring(data.value), tostring(data.value2), tostring(data.value3),
			tostring(data.playerid_1), tostring(data.playerid_2), tostring(data.playerid_3),
			tostring(data.playerid_4), tostring(data.playerid_5), tostring(data.playerid_6))
		local ok, err = pcall(glyph_event, data.playerid_1, "chat", raw)
		if not ok then report_error("EVENT", err) end
	end
end

local function sample_commands()
	local team, me = local_side()
	if not team then return end
	local now = GameRules.GetGameTime()
	local tick = GlobalVars.GetServerTick()
	local cd = team_glyph_cd(team)
	if state.last_cd and cd > state.last_cd + K.CD_JUMP and cd > now then
		glyph_event(team, "cd_jump", string.format("cd_prev=%.2f cd_now=%.2f", state.last_cd, cd))
	end
	state.last_cd = cd
	if not ui.cmd_fallback:Get() and not ui.debug:Get() then return end
	if tick and tick > 0 and tick == state.last_cmd_tick then return end
	state.last_cmd_tick = tick
	for _, player in ipairs(Players.GetAll()) do
		local id = Player.GetPlayerID(player)
		if id >= 0 and id ~= me then
			local hero = Player.GetAssignedHero(player)
			if hero and Entity.GetTeamNum(hero) == team then
				local td = Player.GetTeamPlayer(player, state.cmd_buf)
				local cur = td and tonumber(td.commands_issued)
				if cur then
					local prev = state.cmd_prev[id]
					if prev ~= nil and cur > prev then
						table.insert(state.cmd_events, { id = id, delta = cur - prev, time = now, tick = tick })
						if #state.cmd_events > K.CMD_LIMIT then table.remove(state.cmd_events, 1) end
					end
					state.cmd_prev[id] = cur
				end
			end
		end
	end
	local cutoff = now - K.CMD_KEEP
	while #state.cmd_events > 0 and state.cmd_events[1].time < cutoff do
		table.remove(state.cmd_events, 1)
	end
end

local function status()
	return string.format("net=%s chat466=%d orders547=%d decoded=%d decoder=%s",
		tostring(state.net_seen), state.chat, state.packets, state.decoded, tostring(state.protobuf ~= nil))
end

local function match_commands(entry)
	local by_id = {}
	for _, ev in ipairs(state.cmd_events) do
		local dt = entry.time - ev.time
		if dt >= -K.CMD_AFTER and dt <= K.CMD_BEFORE then
			local gap
			if entry.tick and entry.tick > 0 and ev.tick and ev.tick > 0 then
				gap = math.abs(ev.tick - entry.tick)
			end
			local rec = by_id[ev.id]
			if not rec then
				by_id[ev.id] = { id = ev.id, delta = ev.delta, dt = dt, gap = gap }
			else
				rec.delta = rec.delta + ev.delta
				if math.abs(dt) < math.abs(rec.dt) then rec.dt = dt end
				if gap and (not rec.gap or gap < rec.gap) then rec.gap = gap end
			end
		end
	end
	local exact_tick, all = {}, {}
	for _, rec in pairs(by_id) do
		table.insert(all, rec)
		if rec.gap == 0 then table.insert(exact_tick, rec) end
	end
	local chosen = #exact_tick > 0 and exact_tick or all
	table.sort(chosen, function(a, b)
		return math.abs(a.dt) < math.abs(b.dt)
	end)
	return chosen
end

local function log_glyph_diag(entry)
	if not ui.debug:Get() then return end
	if state.last_chat_raw then
		log(string.format("t=%.3f GLYPH_RAW %s", entry.time, state.last_chat_raw))
	end
	local cmd_parts = {}
	for _, ev in ipairs(state.cmd_events) do
		local dt = entry.time - ev.time
		if dt >= -K.CMD_AFTER and dt <= 1.5 then
			local gap = (entry.tick and entry.tick > 0 and ev.tick and ev.tick > 0) and tostring(ev.tick - entry.tick) or "?"
			table.insert(cmd_parts, string.format("p%d:+%d(dt=%.2f,g=%s)", ev.id, ev.delta, dt, gap))
		end
	end
	log("CMD_WINDOW " .. (#cmd_parts > 0 and table.concat(cmd_parts, " ") or "none"))
	local counts, ids = {}, {}
	for _, pkt in ipairs(state.net_recent) do
		local dt = entry.time - pkt.time
		if dt >= -0.25 and dt <= 1.0 then
			if not counts[pkt.id] then
				counts[pkt.id] = 1
				table.insert(ids, pkt.id)
			else
				counts[pkt.id] = counts[pkt.id] + 1
			end
		end
	end
	table.sort(ids)
	local net_parts = {}
	for _, id in ipairs(ids) do
		table.insert(net_parts, string.format("%d:%d", id, counts[id]))
	end
	log("NET_WINDOW " .. (#net_parts > 0 and table.concat(net_parts, ",") or "none"))
end

local function finish(entry)
	local team, me = local_side()
	if team ~= entry.team or me ~= entry.me then return end
	local author, source, conflict, closest
	local mine = state.self_time and math.abs(entry.time - state.self_time) <= K.SELF_WINDOW
	local unresolved = state.unresolved and math.abs(entry.time - state.unresolved) <= K.SETTLE
	for _, order in ipairs(state.orders) do
		local dt = entry.time - order.time
		local close = math.abs(dt) <= K.SETTLE
		if order.team == team and close then
			if author and author ~= order.id then conflict = true end
			author = order.id
			if entry.tick and entry.tick > 0 and order.tick and order.tick > 0 then
				local gap = math.abs(order.tick - entry.tick)
				if not closest or gap < closest then
					closest, source = gap, order.source
				end
			end
		end
	end
	state.orders, state.self_time, state.unresolved = {}, nil, nil
	local result
	local max_gap = ui.estimate:Get() and 1 or 0
	if mine then
		result = "self"
	elseif not unresolved and not conflict and author and closest and closest <= max_gap then
		local player = find_teammate(author, team, me)
		if player then
			identify(entry, player)
			if entry.name then
				entry.exact = true
				entry.source = source
				push_history(entry)
				result = closest == 0 and "matched" or "adjacent_tick"
			else
				result = "missing_player"
			end
		else
			result = "missing_player"
		end
	else
		if unresolved then result = "unknown_controller"
		elseif conflict then result = "conflict"
		elseif not author then result = "no_ally_order"
		else result = "tick_mismatch" end
	end

	if result ~= "self" and result ~= "matched" and result ~= "adjacent_tick" and ui.cmd_fallback:Get() then
		local candidates = match_commands(entry)
		if #candidates == 1 then
			local rec = candidates[1]
			local player = find_teammate(rec.id, team, me)
			if player then
				identify(entry, player)
				if entry.name then
					author, source, closest = rec.id, "cmd", rec.gap
					entry.probable = true
					entry.source = "cmd"
					entry.name = "~ " .. entry.name
					push_history(entry)
					result = rec.gap == 0 and "cmd_exact_tick" or "cmd_window"
				end
			end
		elseif #candidates > 1 then
			local names = {}
			for i = 1, math.min(#candidates, 4) do
				local player = find_teammate(candidates[i].id, team, me)
				if player then table.insert(names, short_hero_name(player)) end
			end
			if #names > 0 and ui.show_unknown:Get() then
				entry.probable = true
				entry.source = "cmd_multi"
				entry.name = L("gt_candidates") .. table.concat(names, ", ")
				push_history(entry)
			end
			source, result = "cmd_multi", "cmd_conflict"
		end
	end

	if result ~= "self" and result ~= "matched" and result ~= "adjacent_tick"
		and result ~= "cmd_exact_tick" and result ~= "cmd_window" and result ~= "cmd_conflict"
		and ui.show_unknown:Get() then
		entry.unknown = true
		entry.source = result
		entry.name = L("gt_unknown")
		push_history(entry)
	end

	log(string.format("t=%.3f ALLY_GLYPH clock=%s trigger=%s team=%d tick=%s result=%s player=%s source=%s gap=%s %s",
		entry.time, entry.clock, tostring(entry.trigger), team, tostring(entry.tick), result,
		tostring(author or "-"), tostring(source or "-"), tostring(closest or "-"), status()))
	log_glyph_diag(entry)
	state.last_chat_raw = nil
end

function script.OnUpdate()
	if not ui.enable:Get() then return end
	local ok_cmd, err_cmd = pcall(sample_commands)
	if not ok_cmd then report_error("CMD_SAMPLE", err_cmd) end
	if not state.probed and ui.debug:Get() then
		local now = GameRules.GetGameTime()
		if not state.probe_at or now >= state.probe_at then
			local ok, team = pcall(local_side)
			if ok and team then
				if state.started then
					log(string.format("t=%.3f PROBE team=%d %s", now, team, status()))
					state.probed = true
				else
					state.net_seen, state.chat, state.packets, state.decoded = false, 0, 0, 0
					state.started = true
					state.probe_at = now + K.PROBE_DELAY
				end
			else
				if not ok then report_error("PROBE", team) end
				state.started = false
				state.probe_at = now + 1
			end
		end
	end
	local entry = state.pending
	if not entry then return end
	local age = GameRules.GetGameTime() - entry.time
	if age >= 0 and age < K.SETTLE then return end
	state.pending = nil
	if age < 0 or age > 1 then
		state.orders = {}
		return
	end
	local ok, err = pcall(finish, entry)
	if not ok then report_error("FINISH", err) end
end

function script.OnGameEnd()
	reset()
end

do
	local aa = Enum.FontCreate.FONTFLAG_ANTIALIAS
	local bold = Render.LoadFont("Inter", aa, Enum.FontWeight.BOLD)
	local normal = Render.LoadFont("Inter", aa, Enum.FontWeight.MEDIUM)
	local icons = Render.LoadFont("FontAwesomeEx", aa, 400)
	local rounded = Enum.DrawFlags.RoundCornersAll

	local function image_for(unit)
		if not unit or not ui.icon:Get() then return end
		if state.images[unit] == nil then
			local handle = Render.LoadImage("panorama/images/heroes/icons/" .. unit .. "_png.vtex_c")
			state.images[unit] = handle and handle > 0 and handle or false
		end
		return state.images[unit]
	end

	local function draw_row(entry, screen, y, scale, h, opacity)
		local function alpha(value) return math.floor(opacity * value + 0.5) end
		local title = L("gt_glyph")
		local detail = L("gt_empty")
		if entry then
			title = title .. "  " .. entry.clock
			detail = entry.name
		end
		local image = image_for(entry and entry.unit)
		local ts = Render.TextSize(bold, 12 * scale, title)
		local ds = Render.TextSize(normal, 12 * scale, detail)
		local w = math.min(screen.x - 12, math.ceil(h + ts.x + ds.x + 35 * scale))
		local x = math.floor(math.max(6, math.min(screen.x - w - 6, screen.x * ui.x:Get() / 100 - w / 2)))
		local a, b = Vec2(x, y), Vec2(x + w, y + h)
		local r, cy = h / 2, y + h / 2
		if ui.blur:Get() then Render.Blur(a, b, opacity, 1, r, rounded) end
		Render.FilledRect(a, b, Color(14, 16, 18, alpha(184)), r, rounded)
		local white = Color(240, 240, 242, alpha(255))
		local accent = white
		if entry and entry.probable then
			accent = Color(242, 198, 108, alpha(255))
		elseif entry and entry.unknown then
			accent = Color(160, 166, 174, alpha(255))
		end
		if image then
			local size = 24 * scale
			Render.Image(image, Vec2(x + r - size / 2, cy - size / 2), Vec2(size, size),
				Color(255, 255, 255, alpha(255)), size / 2, rounded)
		else
			local gs = Render.TextSize(icons, 15 * scale, K.SHIELD)
			Render.Text(icons, 15 * scale, K.SHIELD, Vec2(x + r - gs.x / 2, cy - gs.y / 2), accent)
		end
		local tx = x + h + 6 * scale
		Render.Text(bold, 12 * scale, title, Vec2(tx, cy - ts.y / 2), white)
		local sep = tx + ts.x + 8 * scale
		local sep_color = (entry and entry.probable)
			and Color(242, 198, 108, alpha(120))
			or Color(255, 255, 255, alpha(46))
		Render.FilledRect(Vec2(sep, cy - 7 * scale), Vec2(sep + 1, cy + 7 * scale), sep_color)
		Render.PushClip(a, Vec2(b.x - 10 * scale, b.y))
		local detail_color = (entry and entry.unknown)
			and Color(168, 174, 182, alpha(255))
			or Color(198, 202, 209, alpha(255))
		local ok, err = pcall(Render.Text, normal, 12 * scale, detail, Vec2(sep + 1 + 8 * scale, cy - ds.y / 2),
			detail_color)
		Render.PopClip()
		if not ok then error(err) end
	end

	local function draw()
		local history = ui.key:IsDown() and not Input.IsInputCaptured()
		local rows = state.history
		if not history and (not ui.notify:Get() or #rows == 0) then return end
		local now, duration = GameRules.GetGameTime(), ui.duration:Get()
		local count = #rows
		if not history then
			count = 0
			for i, entry in ipairs(rows) do
				local elapsed = now - entry.time
				if elapsed < 0 or elapsed >= duration then break end
				count = i
			end
			if count == 0 then return end
		end
		local screen = Render.ScreenSize()
		if screen.x <= 0 or screen.y <= 0 then return end
		local scale = ui.scale:Get() / 100
		local h = 2 * math.floor(16 * scale + 0.5)
		local step = h + math.ceil(4 * scale)
		local y = math.max(0, math.min(ui.y:Get(), screen.y - math.max(1, count) * step))
		for i = 1, math.max(1, count) do
			local opacity = 1
			if not history then
				local elapsed = now - rows[i].time
				opacity = math.min(1, elapsed / 0.15, (duration - elapsed) / 0.3)
			end
			draw_row(rows[i], screen, y, scale, h, opacity)
			y = y + step
		end
	end

	function script.OnDraw()
		if not ui.enable:Get() then return end
		local ok, err = pcall(draw)
		if not ok and err ~= state.error then
			state.error = err
			log("draw error " .. tostring(err))
		end
	end
end

return script
