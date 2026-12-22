--[[
     ~ Overthrow Abuse
     ~ inventory count and custom event trust abuse for Overthrow 3.0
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
		ota_group_shop = "Shop and consumables",
		ota_group_intel = "Intel and cosmetics",
		ota_enable = "Enable",
		ota_shop_preset = "Shop pack",
		ota_preset_pack = "0-cost: full pack",
		ota_preset_conqueror = "0-cost: Conqueror x9900",
		ota_preset_crystals = "0-cost: Power Crystal x100",
		ota_preset_charms = "0-cost: Early Bird x50",
		ota_preset_trinkets = "0-cost: Lucky Trinket x100",
		ota_preset_bp = "0-cost: BP Tier 2 + Trial",
		ota_preset_treasure = "Cheap Treasure 3 x0.001",
		ota_preset_consume_pack = "Consumables x0.001 (pack)",
		ota_buy_preset = "Buy pack",
		ota_inventory_check = "Log inventory counts",
		ota_tip_preset = "The game server computes price as count * item price. Reward items without a price cost 0, fractional counts cut the price.",
		ota_item_name = "Item name",
		ota_item_count = "Count",
		ota_buy_custom = "Buy custom",
		ota_consume_item = "Consumable",
		ota_consume_sub = "BP Trial Consumable (2000 currency)",
		ota_consume_lagresse = "Legendary Lagresse (RARE for all)",
		ota_consume_benefaction = "Breathtaking Benefaction (EPIC for all)",
		ota_consume_gg = "GG Token",
		ota_consume_treasure3 = "Treasure 3",
		ota_consume_treasure_cw = "Treasure Chat Wheel DC",
		ota_consume_treasure1 = "Treasure 1",
		ota_buy_consume = "Buy consumable x0.001",
		ota_consume_burst = "Events per click",
		ota_consume = "Consume by 0.000001",
		ota_tip_consume = "Needs at least one item in inventory. A fractional spent_count keeps the item and triggers the full consume effect if the backend accepts it. For BP Trial Consumable click once, wait for the trial, then spam.",
		ota_target = "Target",
		ota_target_none = "No players",
		ota_modifier = "Modifier",
		ota_mod_bh = "Bounty Hunter Track",
		ota_mod_sb = "Spirit Breaker Charge",
		ota_ping = "Leak ping",
		ota_tip_ping = "Reveals remaining Track or Charge of Darkness time to your team if the target has the modifier.",
		ota_rank = "Own rank",
		ota_rank_bronze = "Bronze",
		ota_rank_silver = "Silver",
		ota_rank_gold = "Gold",
		ota_rank_platinum = "Platinum",
		ota_rank_master = "Master",
		ota_rank_grandmaster = "Grandmaster",
		ota_rank_apply = "Apply rank",
		ota_guild = "Recolor guild tags",
		ota_tip_guild = "The server accepts colors only from the first client in the match.",
		ota_gear_extra = "Extra",
		ota_debug = "Debug log",
	},
	ru = {
		ota_group_shop = "Магазин и расходники",
		ota_group_intel = "Разведка и косметика",
		ota_enable = "Включить",
		ota_shop_preset = "Набор покупок",
		ota_preset_pack = "0-цена: полный набор",
		ota_preset_conqueror = "0-цена: Conqueror x9900",
		ota_preset_crystals = "0-цена: Power Crystal x100",
		ota_preset_charms = "0-цена: Early Bird x50",
		ota_preset_trinkets = "0-цена: Lucky Trinket x100",
		ota_preset_bp = "0-цена: BP Tier 2 + Trial",
		ota_preset_treasure = "Дешёвый Treasure 3 x0.001",
		ota_preset_consume_pack = "Расходники x0.001 (набор)",
		ota_buy_preset = "Купить набор",
		ota_inventory_check = "Показать инвентарь в лог",
		ota_tip_preset = "Сервер считает цену как count * цена предмета. Наградные предметы без цены стоят 0, дробный count уменьшает цену.",
		ota_item_name = "Предмет",
		ota_item_count = "Количество",
		ota_buy_custom = "Купить вручную",
		ota_consume_item = "Расходник",
		ota_consume_sub = "BP Trial Consumable (2000 валюты)",
		ota_consume_lagresse = "Legendary Lagresse (RARE всем)",
		ota_consume_benefaction = "Breathtaking Benefaction (EPIC всем)",
		ota_consume_gg = "GG Token",
		ota_consume_treasure3 = "Treasure 3",
		ota_consume_treasure_cw = "Treasure Chat Wheel DC",
		ota_consume_treasure1 = "Treasure 1",
		ota_buy_consume = "Купить расходник x0.001",
		ota_consume_burst = "Событий за клик",
		ota_consume = "Использовать по 0.000001",
		ota_tip_consume = "Нужен хотя бы один предмет в инвентаре. Дробный spent_count оставляет предмет и запускает полный эффект, если бэкенд его принимает. Для BP Trial Consumable: сначала 1 клик, дождаться триала, потом спам.",
		ota_target = "Цель",
		ota_target_none = "Нет игроков",
		ota_modifier = "Модификатор",
		ota_mod_bh = "Bounty Hunter Track",
		ota_mod_sb = "Spirit Breaker Charge",
		ota_ping = "Пинг с утечкой",
		ota_tip_ping = "Показывает команде остаток Track или Charge of Darkness, если модификатор есть на цели.",
		ota_rank = "Свой ранг",
		ota_rank_bronze = "Бронза",
		ota_rank_silver = "Серебро",
		ota_rank_gold = "Золото",
		ota_rank_platinum = "Платина",
		ota_rank_master = "Мастер",
		ota_rank_grandmaster = "Грандмастер",
		ota_rank_apply = "Выдать себе ранг",
		ota_guild = "Перекрасить теги гильдий",
		ota_tip_guild = "Сервер принимает цвета только от первого клиента за матч.",
		ota_gear_extra = "Дополнительно",
		ota_debug = "Лог отладки",
	},
})

local UI = localization.WrapLibrary(Menu)
local L = localization.Get

local K = {
	CONSUME_AMOUNT = 0.000001,
	FRACTIONAL_BUY_COUNT = 0.001,
	REFRESH_INTERVAL = 1.0,
	PING_MODIFIERS = {
		"modifier_bounty_hunter_track",
		"modifier_spirit_breaker_charge_of_darkness_target",
	},
	CONSUME_ITEMS = {
		"bp_sub_tier_2_consumable",
		"bp_legendary_lagresse",
		"bp_breathtaking_benefaction",
		"bp_gg_token",
		"treasure_3",
		"treasure_chat_wheel_dc",
		"treasure_1",
	},
	WATCH_ITEMS = {
		"battle_pass_tier_2",
		"bp_power_crystal",
		"bp_early_bird_charm",
		"bp_conqueror_presence",
		"bp_lucky_trinket_epic",
		"bp_sub_tier_2_consumable",
		"bp_legendary_lagresse",
		"bp_breathtaking_benefaction",
		"bp_gg_token",
		"treasure_1",
		"treasure_2",
		"treasure_3",
		"treasure_chat_wheel_dc",
	},
	SHOP_PRESETS = {
		{
			{ "battle_pass_tier_2", 1 },
			{ "bp_power_crystal", 100 },
			{ "bp_early_bird_charm", 50 },
			{ "bp_conqueror_presence", 9900 },
			{ "bp_lucky_trinket_epic", 100 },
			{ "bp_sub_tier_2_consumable", 1 },
		},
		{
			{ "bp_conqueror_presence", 9900 },
		},
		{
			{ "bp_power_crystal", 100 },
		},
		{
			{ "bp_early_bird_charm", 50 },
		},
		{
			{ "bp_lucky_trinket_epic", 100 },
		},
		{
			{ "battle_pass_tier_2", 1 },
			{ "bp_sub_tier_2_consumable", 1 },
		},
		{
			{ "treasure_3", 0.001 },
		},
		{
			{ "treasure_3", 0.001 },
			{ "treasure_chat_wheel_dc", 0.001 },
			{ "bp_legendary_lagresse", 0.001 },
			{ "bp_breathtaking_benefaction", 0.001 },
			{ "bp_gg_token", 0.001 },
			{ "bp_sub_tier_2_consumable", 0.001 },
		},
	},
}

local ui = {}
local refresh_disabled

local state = {
	targets = {},
	local_id = nil,
	last_refresh = -1000,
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

local function schedule_inventory_report(names, delay)
	local encoded = {}
	for index = 1, #names do
		encoded[index] = encode_string(names[index])
	end
	local js = string.format(
		'$.Schedule(%s,function(){if(!GameUI||!GameUI.Inventory||!GameUI.Inventory.GetItemCount){$.Msg("[Overthrow Abuse] inventory API unavailable");return;}var n=[%s];var p=[];for(var i=0;i<n.length;i++){p.push(n[i]+"="+GameUI.Inventory.GetItemCount(n[i]));}$.Msg("[Overthrow Abuse] inventory: "+p.join(", "));});',
		tostring(delay),
		table.concat(encoded, ",")
	)
	Engine.RunScript(js)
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

local function action_buy_preset()
	if not action_ready() then
		return
	end
	local preset = K.SHOP_PRESETS[ui.shop_preset:Get() + 1]
	if not preset then
		return
	end
	local events = {}
	local names = {}
	for _, item in ipairs(preset) do
		names[#names + 1] = item[1]
		events[#events + 1] = {
			"WebInventory:purchase",
			{ item_name = item[1], count = item[2] },
		}
	end
	send_events(events)
	schedule_inventory_report(names, 2)
	log("preset bought index=" .. ui.shop_preset:Get())
end

local function action_buy_custom()
	if not action_ready() then
		return
	end
	local item_name = ui.item_name:Get()
	local count = tonumber(ui.item_count:Get())
	if not item_name or item_name == "" or not count or count <= 0 then
		return
	end
	send_event("WebInventory:purchase", { item_name = item_name, count = count })
	schedule_inventory_report({ item_name }, 2)
	log("custom purchase " .. item_name .. " x" .. tostring(count))
end

local function action_buy_consume()
	if not action_ready() then
		return
	end
	local item_name = K.CONSUME_ITEMS[ui.consume_item:Get() + 1]
	if not item_name then
		return
	end
	send_event("WebInventory:purchase", {
		item_name = item_name,
		count = K.FRACTIONAL_BUY_COUNT,
	})
	schedule_inventory_report({ item_name }, 2)
	log("consumable bought " .. item_name)
end

local function action_inventory()
	if not action_ready() then
		return
	end
	schedule_inventory_report(K.WATCH_ITEMS, 0)
	log("inventory report requested")
end

local function action_consume()
	if not action_ready() then
		return
	end
	local item_name = K.CONSUME_ITEMS[ui.consume_item:Get() + 1]
	if not item_name then
		return
	end
	local events = {}
	for _ = 1, ui.consume_burst:Get() do
		events[#events + 1] = {
			"WebInventory:consume",
			{
				item_name = item_name,
				consumed_count = K.CONSUME_AMOUNT,
			},
		}
	end
	send_events(events)
	schedule_inventory_report({ item_name }, 2)
	log("consumed " .. item_name .. " x" .. #events)
end

local function action_rank()
	if not action_ready() then
		return
	end
	send_event("custom_chat:update_hero_rank", { hero_rank = ui.rank:Get() })
	log("own hero rank sent")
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
		colors[tostring(player_id)] = "#ffd700ff"
	end
	send_event("custom_chat:update_guild_tag_colors", { colors = colors })
	log("guild tag colors sent")
end

do
	local tab = UI.Create("Scripts", "Scripts", "Overthrow Abuse")
	tab:Icon("\u{f0e7}")

	local page = tab:Create("Main")
	local shop_group = page:Create("ota_group_shop", Enum.GroupSide.Left)
	local intel_group = page:Create("ota_group_intel", Enum.GroupSide.Right)

	ui.enable = shop_group:Switch("ota_enable", false, "\u{f011}")
	local gear = ui.enable:Gear("ota_gear_extra")
	ui.debug = gear:Switch("ota_debug", false, "\u{f188}")

	ui.shop_preset = shop_group:Combo("ota_shop_preset", {
		"ota_preset_pack",
		"ota_preset_conqueror",
		"ota_preset_crystals",
		"ota_preset_charms",
		"ota_preset_trinkets",
		"ota_preset_bp",
		"ota_preset_treasure",
		"ota_preset_consume_pack",
	}, 0)
	ui.shop_preset:Icon("\u{f0c0}")

	ui.buy_preset = shop_group:Button("ota_buy_preset", action_buy_preset)
	ui.buy_preset:Icon("\u{f07b}")
	ui.buy_preset:ToolTip("ota_tip_preset")

	ui.inventory_check = shop_group:Button("ota_inventory_check", action_inventory)
	ui.inventory_check:Icon("\u{f06e}")

	ui.item_name = shop_group:Input("ota_item_name", "battle_pass_tier_2")
	ui.item_name:Icon("\u{f0c0}")

	ui.item_count = shop_group:Input("ota_item_count", "1")
	ui.item_count:Icon("\u{f0c0}")

	ui.buy_custom = shop_group:Button("ota_buy_custom", action_buy_custom)
	ui.buy_custom:Icon("\u{f07b}")

	ui.consume_item = shop_group:Combo("ota_consume_item", {
		"ota_consume_sub",
		"ota_consume_lagresse",
		"ota_consume_benefaction",
		"ota_consume_gg",
		"ota_consume_treasure3",
		"ota_consume_treasure_cw",
		"ota_consume_treasure1",
	}, 0)
	ui.consume_item:Icon("\u{f0c0}")

	ui.buy_consume = shop_group:Button("ota_buy_consume", action_buy_consume)
	ui.buy_consume:Icon("\u{f07b}")

	ui.consume_burst = shop_group:Slider("ota_consume_burst", 1, 50, 1, "%d")
	ui.consume_burst:Icon("\u{f0c0}")

	ui.consume = shop_group:Button("ota_consume", action_consume)
	ui.consume:Icon("\u{f0e7}")
	ui.consume:ToolTip("ota_tip_consume")

	ui.target = intel_group:Combo("ota_target", { "ota_target_none" }, 0)
	ui.target:Icon("\u{f0c0}")

	ui.modifier = intel_group:Combo("ota_modifier", { "ota_mod_bh", "ota_mod_sb" }, 0)
	ui.modifier:Icon("\u{f1ce}")

	ui.ping = intel_group:Button("ota_ping", action_ping)
	ui.ping:Icon("\u{f05a}")
	ui.ping:ToolTip("ota_tip_ping")

	ui.rank = intel_group:Combo("ota_rank", {
		"ota_rank_bronze",
		"ota_rank_silver",
		"ota_rank_gold",
		"ota_rank_platinum",
		"ota_rank_master",
		"ota_rank_grandmaster",
	}, 5)
	ui.rank:Icon("\u{f091}")

	ui.rank_button = intel_group:Button("ota_rank_apply", action_rank)
	ui.rank_button:Icon("\u{f091}")

	ui.guild = intel_group:Button("ota_guild", action_guild)
	ui.guild:Icon("\u{f043}")
	ui.guild:ToolTip("ota_tip_guild")
end

refresh_disabled = function()
	local on = ui.enable:Get()
	local active = on and Engine.IsInGame()
	local has_target = active and #state.targets > 0
	ui.debug:Disabled(not on)
	ui.shop_preset:Disabled(not active)
	ui.buy_preset:Disabled(not active)
	ui.inventory_check:Disabled(not active)
	ui.item_name:Disabled(not active)
	ui.item_count:Disabled(not active)
	ui.buy_custom:Disabled(not active)
	ui.consume_item:Disabled(not active)
	ui.buy_consume:Disabled(not active)
	ui.consume_burst:Disabled(not active)
	ui.consume:Disabled(not active)
	ui.target:Disabled(not active)
	ui.modifier:Disabled(not has_target)
	ui.ping:Disabled(not has_target)
	ui.rank:Disabled(not active)
	ui.rank_button:Disabled(not active)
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
end

function script.OnGameEnd()
	state.targets = {}
	state.last_refresh = -K.REFRESH_INTERVAL
	if ui.target then
		ui.target:Update({ L("ota_target_none") }, 0)
	end
	refresh_disabled()
end

return script
