--[[
     ~ Ratten Abuse
     ~ item stash theft for Rattenrun via custom events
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
		rt_group_actions = "Actions",
		rt_group_control = "Control",
		rt_enable = "Enable",
		rt_gear_extra = "Extra",
		rt_debug = "Debug log",
		rt_close_logs = "Close log streams",
		rt_close_logs_tip = "Sends debug_log_close for every player slot. Works only if an admin log window is open.",
		rt_target = "Target",
		rt_target_all = "All players",
		rt_steal = "Steal to stash",
		rt_steal_tip = "Moves the target's items into your custom stash. Stand in your fountain.",
		rt_to_inventory = "Steal to inventory",
		rt_to_inventory_tip = "Steals the target's items and moves them into your free inventory slots. Extras stay in the stash.",
		rt_sweep = "Steal and sell",
		rt_sweep_tip = "Steals the target's items, then sells them. Keep two inventory slots free.",
		rt_stash_move = "Stash to inventory",
		rt_stash_move_tip = "Moves stolen stash entries into free inventory slots.",
		rt_sell_stash = "Sell stash",
		rt_sell_tip = "Sells everything in your custom stash. Stand in your fountain.",
		rt_auto = "Auto sweep",
		rt_gear_auto = "Auto sweep",
		rt_auto_mode = "Mode",
		rt_mode_stash = "To stash",
		rt_mode_inventory = "To inventory",
		rt_mode_sell = "Steal and sell",
		rt_interval = "Interval",
		rt_key = "Hotkey",
		rt_bind_name = "Steal to stash",
	},
	ru = {
		rt_group_actions = "Действия",
		rt_group_control = "Управление",
		rt_enable = "Включить",
		rt_gear_extra = "Дополнительно",
		rt_debug = "Лог отладки",
		rt_close_logs = "Закрыть потоки логов",
		rt_close_logs_tip = "Шлёт debug_log_close для всех слотов игроков. Работает, только если у админа открыто окно лога.",
		rt_target = "Цель",
		rt_target_all = "Все игроки",
		rt_steal = "Забрать в stash",
		rt_steal_tip = "Переносит предметы цели в твой custom-stash. Нужно стоять в фонтане.",
		rt_to_inventory = "Забрать в инвентарь",
		rt_to_inventory_tip = "Забирает предметы цели и переносит в свободные слоты инвентаря. Лишнее остаётся в stash.",
		rt_sweep = "Забрать и продать",
		rt_sweep_tip = "Забирает предметы цели и продаёт их. Держи два свободных слота инвентаря.",
		rt_stash_move = "Stash в инвентарь",
		rt_stash_move_tip = "Переносит украденное из stash в свободные слоты инвентаря.",
		rt_sell_stash = "Продать stash",
		rt_sell_tip = "Продаёт всё из твоего custom-stash. Нужно стоять в фонтане.",
		rt_auto = "Авто-сбор",
		rt_gear_auto = "Авто-сбор",
		rt_auto_mode = "Режим",
		rt_mode_stash = "В stash",
		rt_mode_inventory = "В инвентарь",
		rt_mode_sell = "Забрать и продать",
		rt_interval = "Интервал",
		rt_key = "Клавиша",
		rt_bind_name = "Забрать в stash",
	},
})

local UI = localization.WrapLibrary(Menu)
local L = localization.Get

local K = {
	TARGET_REFRESH = 1.0,
	AUTO_MODES = { "stash", "inventory", "sell" },
}

local ui = {}

local state = {
	targets = {},
	local_id = nil,
	last_targets = -1000,
	next_auto = 0,
}

local function log(text)
	if ui.debug:Get() then
		Log.Write("[Ratten Abuse] " .. text)
	end
end

local function collect_targets()
	local list = {}
	local local_player = Players.GetLocal()
	state.local_id = local_player and Player.GetPlayerID(local_player) or nil
	for _, player in ipairs(Players.GetAll() or {}) do
		local player_id = Player.GetPlayerID(player)
		if player_id and player_id >= 0 and player_id ~= state.local_id then
			list[#list + 1] = { id = player_id, name = Player.GetName(player) or "?" }
		end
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
		if left[index].id ~= right[index].id or left[index].name ~= right[index].name then
			return false
		end
	end
	return true
end

local function refresh_targets()
	local targets = {}
	if Engine.IsInGame() then
		targets = collect_targets()
	end
	if targets_same(state.targets, targets) then
		return
	end
	local previous_id = nil
	local previous_index = ui.target and ui.target:Get() or 0
	if previous_index >= 1 and state.targets[previous_index] then
		previous_id = state.targets[previous_index].id
	end
	state.targets = targets
	local items = { "rt_target_all" }
	local selected = 0
	for index, entry in ipairs(targets) do
		items[#items + 1] = "#" .. entry.id .. " " .. entry.name
		if entry.id == previous_id then
			selected = index
		end
	end
	if ui.target then
		ui.target:Update(items, selected)
	end
end

local function selected_target_id()
	local index = ui.target and ui.target:Get() or 0
	local entry = state.targets[index]
	return entry and entry.id or -1
end

local function steal_js(target_id, mode)
	local mode_literal = string.format("%q", mode or "stash")
	return [==[
(function () {
	var me = Players.GetLocalPlayer();
	var runtime = GameEvents.uiSecurityRuntime;
	var key = runtime && runtime.securityKey;
	var hero = Players.GetPlayerHeroEntityIndex(me);
	if (!key || !(hero > 0)) {
		$.Msg("[Ratten Abuse] not ready: security key or hero is missing");
		return;
	}
	var target = ]==] .. tostring(target_id) .. [==[;
	var mode = ]==] .. mode_literal .. [==[;
	var slots = [0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14];
	var stash = CustomNetTables.GetTableValue("players", "player_" + me + "_bonus_stash_items") || {};
	var cursor = 0;
	var jobs = [];
	var sent = [];
	var free = [];
	function next_slot() {
		for (;;) {
			var name = "SLOT_" + cursor;
			cursor += 1;
			if (stash[name] === undefined) {
				return name;
			}
		}
	}
	function send(name, data) {
		data.PlayerID = me;
		data.security_key = key;
		GameEvents.SendCustomGameEventToServer(name, data);
	}
	function find_free_slots() {
		for (var s = 0; s < 9; s += 1) {
			var item = -1;
			try {
				item = Entities.GetItemInSlot(hero, s);
			} catch (e) {
				item = -1;
			}
			if (!(typeof item === "number" && item > 0)) {
				free.push(s);
			}
		}
	}
	if (mode === "inventory") {
		find_free_slots();
	}
	for (var pid = 0; pid < 24; pid += 1) {
		if (pid === me || (target >= 0 && pid !== target)) {
			continue;
		}
		var victim = Players.GetPlayerHeroEntityIndex(pid);
		if (!(victim > 0)) {
			continue;
		}
		for (var i = 0; i < slots.length; i += 1) {
			var ent = -1;
			try {
				ent = Entities.GetItemInSlot(victim, slots[i]);
			} catch (e) {
				ent = -1;
			}
			if (typeof ent === "number" && ent > 0) {
				var item_name = "";
				try {
					item_name = Abilities.GetAbilityName(ent);
				} catch (e2) {
					item_name = "?";
				}
				jobs.push({ ent: ent, pid: pid, name: item_name });
			}
		}
	}
	if (jobs.length === 0) {
		$.Msg("[Ratten Abuse] no visible items");
		return;
	}
	jobs.forEach(function (job, index) {
		$.Schedule(index * 0.2, function () {
			var slot = next_slot();
			stash[slot] = { item: job.ent };
			send("items_move_to_custom_stash", { item: job.ent, slot: slot });
			sent.push(job.ent);
			$.Msg("[Ratten Abuse] steal " + job.name + " ent=" + job.ent + " from pid=" + job.pid + " slot=" + slot);
			if (mode !== "inventory") {
				return;
			}
			var dest = free.shift();
			if (dest === undefined) {
				$.Msg("[Ratten Abuse] no free inventory slot for ent=" + job.ent + ", stays in stash");
				return;
			}
			$.Schedule(0.15, function () {
				send("items_move_from_custom_stash", { item: job.ent, slot: dest });
				$.Msg("[Ratten Abuse] move ent=" + job.ent + " to inventory slot " + dest);
			});
		});
	});
	if (mode !== "sell") {
		$.Msg("[Ratten Abuse] scheduled " + jobs.length + " steal(s), mode=" + mode);
		return;
	}
	$.Schedule(jobs.length * 0.2 + 0.6, function () {
		sent.forEach(function (ent, index) {
			$.Schedule(index * 0.1, function () {
				send("items_sell_from_custom_stash", { item: ent });
			});
		});
		$.Msg("[Ratten Abuse] sold " + sent.length + " stolen item(s)");
	});
})();
]==]
end

local sell_stash_js = [==[
(function () {
	var me = Players.GetLocalPlayer();
	var runtime = GameEvents.uiSecurityRuntime;
	var key = runtime && runtime.securityKey;
	if (!key) {
		$.Msg("[Ratten Abuse] security key is not ready");
		return;
	}
	var stash = CustomNetTables.GetTableValue("players", "player_" + me + "_bonus_stash_items") || {};
	var count = 0;
	Object.keys(stash).forEach(function (slot) {
		var info = stash[slot];
		if (!info || typeof info.item !== "number") {
			return;
		}
		var ent = info.item;
		$.Schedule(count * 0.1, function () {
			GameEvents.SendCustomGameEventToServer("items_sell_from_custom_stash", {
				PlayerID: me,
				security_key: key,
				item: ent,
			});
		});
		count += 1;
	});
	$.Msg("[Ratten Abuse] scheduled " + count + " sale(s)");
})();
]==]

local stash_move_js = [==[
(function () {
	var me = Players.GetLocalPlayer();
	var runtime = GameEvents.uiSecurityRuntime;
	var key = runtime && runtime.securityKey;
	var hero = Players.GetPlayerHeroEntityIndex(me);
	if (!key || !(hero > 0)) {
		$.Msg("[Ratten Abuse] not ready: security key or hero is missing");
		return;
	}
	var stash = CustomNetTables.GetTableValue("players", "player_" + me + "_bonus_stash_items") || {};
	var entries = [];
	Object.keys(stash).forEach(function (slot) {
		var info = stash[slot];
		if (!info || typeof info.item !== "number") {
			return;
		}
		entries.push(info.item);
	});
	var free = [];
	for (var s = 0; s < 9; s += 1) {
		var item = -1;
		try {
			item = Entities.GetItemInSlot(hero, s);
		} catch (e) {
			item = -1;
		}
		if (!(typeof item === "number" && item > 0)) {
			free.push(s);
		}
	}
	var count = 0;
	entries.forEach(function (ent) {
		var dest = free.shift();
		if (dest === undefined) {
			return;
		}
		$.Schedule(count * 0.15, function () {
			GameEvents.SendCustomGameEventToServer("items_move_from_custom_stash", {
				PlayerID: me,
				security_key: key,
				item: ent,
				slot: dest,
			});
		});
		count += 1;
	});
	$.Msg("[Ratten Abuse] moving " + count + " stash item(s) to inventory");
})();
]==]

local close_logs_js = [==[
(function () {
	for (var pid = 0; pid < 24; pid += 1) {
		GameEvents.SendCustomGameEventToServer("debug_log_close", { PlayerID: pid });
	}
	$.Msg("[Ratten Abuse] debug_log_close sent for 24 player slot(s)");
})();
]==]

local function run_script(code)
	if not Engine.RunScript(code) then
		log("RunScript returned false")
		return false
	end
	return true
end

local function action_ready()
	return ui.enable and ui.enable:Get() and Engine.IsInGame()
end

local function run_steal(mode)
	if not action_ready() then
		return
	end
	local target_id = selected_target_id()
	if run_script(steal_js(target_id, mode)) then
		log("steal sent mode=" .. mode .. " target=" .. tostring(target_id))
	end
end

local function action_steal()
	run_steal("stash")
end

local function action_to_inventory()
	run_steal("inventory")
end

local function action_sweep()
	run_steal("sell")
end

local function action_stash_move()
	if not action_ready() then
		return
	end
	if run_script(stash_move_js) then
		log("stash move sent")
	end
end

local function action_sell_stash()
	if not action_ready() then
		return
	end
	if run_script(sell_stash_js) then
		log("stash sale sent")
	end
end

local function action_close_logs()
	if not action_ready() then
		return
	end
	if run_script(close_logs_js) then
		log("log streams close sent")
	end
end

local function auto_tick()
	local now = GameRules.GetGameTime()
	if now < state.next_auto then
		return
	end
	state.next_auto = now + ui.interval:Get()
	local mode = K.AUTO_MODES[ui.auto_mode:Get() + 1] or "stash"
	local target_id = selected_target_id()
	if run_script(steal_js(target_id, mode)) then
		log("auto sweep mode=" .. mode .. " target=" .. tostring(target_id))
	end
end

do
	local tab = UI.Create("Scripts", "Scripts", "Ratten Abuse")
	tab:Icon("\u{f0c1}")

	local page = tab:Create("Settings")
	local actions = page:Create("rt_group_actions", Enum.GroupSide.Left)
	local control = page:Create("rt_group_control", Enum.GroupSide.Right)

	ui.enable = actions:Switch("rt_enable", false, "\u{f011}")
	local gear = ui.enable:Gear("rt_gear_extra")
	ui.debug = gear:Switch("rt_debug", false, "\u{f188}")
	ui.close_logs = gear:Button("rt_close_logs", action_close_logs)
	ui.close_logs:Icon("\u{f070}")
	ui.close_logs:ToolTip("rt_close_logs_tip")

	ui.target = actions:Combo("rt_target", { "rt_target_all" }, 0)
	ui.target:Icon("\u{f05b}")

	ui.steal = actions:Button("rt_steal", action_steal)
	ui.steal:Icon("\u{f0c1}")
	ui.steal:ToolTip("rt_steal_tip")

	ui.to_inventory = actions:Button("rt_to_inventory", action_to_inventory)
	ui.to_inventory:Icon("\u{f0c1}")
	ui.to_inventory:ToolTip("rt_to_inventory_tip")

	ui.sweep = actions:Button("rt_sweep", action_sweep)
	ui.sweep:Icon("\u{f155}")
	ui.sweep:ToolTip("rt_sweep_tip")

	ui.stash_move = actions:Button("rt_stash_move", action_stash_move)
	ui.stash_move:Icon("\u{f0c1}")
	ui.stash_move:ToolTip("rt_stash_move_tip")

	ui.sell_stash = actions:Button("rt_sell_stash", action_sell_stash)
	ui.sell_stash:Icon("\u{f09c}")
	ui.sell_stash:ToolTip("rt_sell_tip")

	ui.auto = control:Switch("rt_auto", false, "\u{f021}")
	local auto_gear = ui.auto:Gear("rt_gear_auto")
	ui.auto_mode = auto_gear:Combo("rt_auto_mode", { "rt_mode_stash", "rt_mode_inventory", "rt_mode_sell" }, 0)
	ui.auto_mode:Icon("\u{f0c1}")
	ui.interval = auto_gear:Slider("rt_interval", 3, 30, 5, "%d s")
	ui.interval:Icon("\u{f017}")

	ui.key = control:Bind("rt_key", Enum.ButtonCode.KEY_NONE, "\u{f11c}")
end

local function refresh_bind_name()
	ui.key:Properties(L("rt_bind_name"))
end

refresh_bind_name()
local language = Menu.Find("SettingsHidden", "", "", "", "Main", "Language")
if language then
	language:SetCallback(refresh_bind_name)
end

local function refresh_disabled()
	local enabled = ui.enable:Get()
	local active = enabled and Engine.IsInGame()
	local auto = enabled and ui.auto:Get()
	ui.debug:Disabled(not enabled)
	ui.close_logs:Disabled(not active)
	ui.target:Disabled(not active)
	ui.steal:Disabled(not active)
	ui.to_inventory:Disabled(not active)
	ui.sweep:Disabled(not active)
	ui.stash_move:Disabled(not active)
	ui.sell_stash:Disabled(not active)
	ui.auto:Disabled(not enabled)
	ui.auto_mode:Disabled(not auto)
	ui.interval:Disabled(not auto)
	ui.key:Disabled(not enabled)
end

local function on_enable_change()
	state.last_targets = -1000
	state.next_auto = 0
	refresh_targets()
	refresh_disabled()
end

ui.enable:SetCallback(on_enable_change, true)
ui.auto:SetCallback(refresh_disabled)

local script = {}

function script.OnUpdate()
	if not ui.enable:Get() or not Engine.IsInGame() then
		return
	end
	local now = GameRules.GetGameTime()
	if now - state.last_targets >= K.TARGET_REFRESH then
		state.last_targets = now
		refresh_targets()
	end
	if ui.key:IsPressed() and not Input.IsInputCaptured() then
		action_steal()
	end
	if ui.auto:Get() then
		auto_tick()
	end
end

function script.OnGameEnd()
	state.targets = {}
	state.last_targets = -1000
	state.next_auto = 0
	if ui.target then
		ui.target:Update({ "rt_target_all" }, 0)
	end
	refresh_disabled()
end

return script
