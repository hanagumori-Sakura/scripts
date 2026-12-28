--[[
     ~ Bex
     ~ Полное комбо, предикт, предметы, контроль юнитов и логика Howling Mass / Engorge для Bex
     ~ author: Hanagumori
]]

local SCRIPT_VERSION = "1.4.4"
local UPDATE_URL = "https://raw.githubusercontent.com/hanagumori-Sakura/scripts/main/Bex.lua"
-- CHANGELOG_START
-- ver: 1.4.4
-- ru: Исправлен срыв и двойной каст Engorge: отдельный engorge_cast_until и проверка кастера Modifier.GetCaster вместо слепого engorge_until
-- ru: Убран спам bex_shriek_aim во время cast point 3-го скилла и добавлена пауза bex_ult_roll после no-target Shriek в ульте
-- ru: В cast_ally_item добавлена проверка активных баффов Glimmer/Solar/Pavise/Lotus против двойных сейвов
-- ru: AoE/ground и self-предметы (Veil, Gleipnir, Blood Grenade, Fallen Sky, Meteor/Starforge, chase-форс) теперь работают сквозь Lotus/Linken
-- ru: Mask of Madness проверяет готовность всех 6 способностей Bex, добавлены nil-гарды, сброс await_attack_until при потере цели и тайминг Eul's >= 1.9с
-- ru: Уточнено описание Mirror Shield в Сбитии Linken, добавлены бережные проверки для Refresher и BKB/Manta/Disperser при выносе в Engorge
-- ru: В control_units ограничен радиус движения к курсору, расширены слоты скиллов до 0..5 и добавлен предикт bodyblock; возвращён fallback на себя в Eldritch Grasp, удалён мёртвый engorge_until и добавлен разовый debug-лог модификаторов Madness
-- en: Fixed Engorge cancel and double-cast: split engorge_cast_until and check Modifier.GetCaster instead of blind engorge_until
-- en: Stopped bex_shriek_aim spam during 3rd spell cast point and delayed bex_ult_roll after ult Shriek cast
-- en: Added active buff checks in cast_ally_item (Glimmer/Solar/Pavise/Lotus) to prevent duplicate saves
-- en: AoE/ground and self items (Veil, Gleipnir, Blood Grenade, Fallen Sky, Meteor/Starforge, chase push) now bypass Lotus/Linken blocks
-- en: Mask of Madness now checks all 6 Bex abilities, added nil guards, early await_attack_until reset, and Eul's window >= 1.9s
-- en: Clarified Mirror Shield label in Linken Breaker, added conservative checks for Refresher and BKB/Manta/Disperser during Engorge pull
-- en: Scoped control_units cursor move to search range, extended ability scan to slots 0..5, predicted bodyblock positions, restored solo self-fallback in Eldritch Grasp, removed dead engorge_until, and added one-shot madness modifier debug logging
-- ver: 1.4.3
-- ru: Исправлен Starforge (был CastTarget вместо CastPosition) и добавлена общая логика Meteor Hammer / Starforge (работает и во время Howling Mass, кроме выноса в Engorge, с защитой канала)
-- ru: В Настройки предметов добавлен переключатель Использовать Refresher с gear-настройками (только скиллы, мин. врагов, HP и мана)
-- ru: Исправлен запуск Meteor Hammer / Starforge: учёт Hex (Sheepstick), любой контроль/замедление, полёт Gleipnir/Atos, кластер >=2 врагов, защита канала meteor_guard_until и сохранение цели в Eul's/Wind Waker
-- ru: Панель Что нового? стала компактнее (макс. ширина 520px) с переносом длинных строк
-- en: Fixed Starforge (was CastTarget instead of CastPosition) and added unified Meteor Hammer / Starforge logic (works during Howling Mass, paused while pulling in Engorge, with channel protection)
-- en: Added Use Refresher toggle with gear conditions in Items Settings (abilities only, min enemies, HP, and mana)
-- en: Fixed Meteor Hammer / Starforge triggering: counts Hex (Sheepstick), any CC/slow, incoming Gleipnir/Atos root, 2+ enemy clumps, protects channel with meteor_guard_until, and keeps cycloned targets for Eul's/Wind Waker timing
-- en: Made What's new panel more compact (max width 520px) with automatic word wrapping
-- ver: 1.4.2
-- ru: Исправлен краш OnDraw при нейтральном предмете (не передавалась theme в draw_pill)
-- ru: Исправлен сброс hud_cache в clear_match, индексация слотов Ability0..6, перезапись callback языка и опечатка ВКЛ/ВЫКЛ
-- ru: Усилена логика боя: Linken не блокирует остальные предметы, разделены Linken и Lotus/Counterspell, убран авто-сайленс от Mask of Madness
-- ru: Сокращены слепые таймеры shriek_guard_until, engorge_until и item_cd, сейвы и движение работают при Blade Mail
-- ru: Исправлены pick_grasp_unit, проверки дебаффов DoT-предметов, условие Meteor Hammer, мёртвая зона кайта и unit_cd для tendril
-- ru: Исправлен орб-волк в Hit & Run (включая To cursor): ожидание вылета снаряда через OnProjectile, учёт AttackAnimationPoint, поворота и пинга
-- ru: В панели Что нового? иконка Bex заменена на портрет героя с рамкой
-- ru: Убран дубль порядка скиллов в Вне ульты: приоритет теперь задаётся перетаскиванием иконок в Способности
-- en: Fixed OnDraw crash with neutral item (missing theme arg in draw_pill)
-- en: Fixed hud_cache reset in clear_match, Ability0..6 slot indexing, overwritten language callback, and RU LMB label typo
-- en: Fixed combat logic: Linken no longer aborts all items, split Linken vs Lotus/Counterspell, prevented Mask of Madness self-silence
-- en: Shortened blind shriek_guard_until, engorge_until, and item_cd timers, kept saves and movement active into Blade Mail
-- en: Fixed pick_grasp_unit fallback, DoT item debuff checks, Meteor Hammer CC condition, kite deadzone, and tendril unit_cd
-- en: Fixed Hit & Run orb-walking (including To cursor): waits for projectile launch via OnProjectile with AttackAnimationPoint, turn, and latency timing
-- en: Replaced Bex icon with the framed hero portrait inside the What's new panel
-- en: Removed duplicate spell order in Outside ultimate: priority is now configured by dragging icons in Abilities
-- ver: 1.4.1
-- ru: Обновлён дизайн HUD-индикаторов: цвет ON и обводка синхронизируются с акцентом темы чита, добавлены скругление и тень для читаемости
-- en: Updated HUD indicator visuals: ON text and border sync with the cheat theme accent, added rounded corners and subtle shadow for readability
-- ver: 1.4.0
-- ru: Исправлен индикатор способностей и предметов: скрывается при выборе другого юнита/врага/курьера, не сбивает позиции на своём герое и не дёргает Panorama каждые 10 сек (убраны микрофризы)
-- en: Fixed abilities and items indicator: hides when selecting another unit/enemy/courier, stops misaligning hero slots, and caches Panorama bounds without periodic 10s refreshes (eliminated stutters)
-- ver: 1.3.9
-- ru: Улучшена логика Shriek of Shuggoth вне ульты: если на цели уже есть Потеря рассудка, луч переключается на ближайшего врага без него без смены цели комбо, а если таких врагов нет и включён Автостоп Shriek, канал отменяется
-- en: Improved non-ult Shriek of Shuggoth: if the target already has Madness debuff, aims at the nearest enemy without it without changing combo target, and cancels the channel if none are nearby and Auto-stop Shriek is enabled
-- ver: 1.3.8
-- ru: Исправлен критический баг с Caduceus и Force Staff: проверка полёта теперь смотрит только активные модификаторы modifier_item_forcestaff_active и modifier_item_hurricane_pike_active вместо пассивного modifier_item_caduceus
-- en: Fixed critical bug with Caduceus and Force Staff: forced motion check now matches only active modifiers modifier_item_forcestaff_active and modifier_item_hurricane_pike_active instead of passive modifier_item_caduceus
-- ver: 1.3.7
-- ru: Усилена защита от взаимного сбития скиллов и предметов (Meteor Hammer, Manta, Blink, Engorge, Howling Mass)
-- ru: do_hit_and_run и атаки теперь ждут combat.next_order, добавлена единая проверка is_in_forced_motion
-- ru: delay_order учитывает пинг для направленных предметов, а is_casting_phase проверяет также слоты предметов
-- en: Strengthened anti-cancel protection between spells and items (Meteor Hammer, Manta, Blink, Engorge, Howling Mass)
-- en: do_hit_and_run and attacks now wait for combat.next_order, added unified is_in_forced_motion check
-- en: delay_order accounts for latency on directional items and is_casting_phase also checks item slots
-- ver: 1.3.6
-- ru: Исправлен срыв Shriek of Shuggoth во время полёта от Hurricane Pike, Force Staff и Caduceus
-- en: Fixed Shriek of Shuggoth canceling during Hurricane Pike, Force Staff, and Caduceus push movement
-- ver: 1.3.5
-- ru: Усилена защита старта Shriek of Shuggoth и добавлен разовый лог состояния канала для диагностики
-- en: Strengthened Shriek of Shuggoth cast guard and added one-shot channel state debug log
-- ver: 1.3.4
-- ru: Исправлена отмена Shriek of Shuggoth (3-й скилл) другими предметами и скиллами во время старта каста
-- ru: Добавлена защита shriek_guard_until и убраны микроподрагивания Hit & Run между приказами
-- en: Fixed Shriek of Shuggoth (3rd spell) getting canceled by items/spells during cast startup
-- en: Added shriek_guard_until lock and removed Hit & Run micro-jitter between orders
-- ver: 1.3.3
-- ru: Во время ульты Howling Mass без цели Bex теперь катится за курсором вместо остановки
-- en: During Howling Mass without a target, Bex now rolls toward the cursor instead of standing still
-- ver: 1.3.2
-- ru: В форме Бесплотности (у себя или у врага) герой бегает за курсором и продолжает кастить комбо без автоатак
-- en: While Ethereal (self or target), Bex follows the cursor and keeps casting combo without auto-attacking
-- ver: 1.3.1
-- ru: Исправлен Контроллер юнитов: курьер больше не участвует в комбо и не бегает к курсору
-- ru: Убраны ситуативные предметы из Использования предметов (Wand, Stick, Faerie Fire, Holy Locket, Pavise)
-- ru: Добавлен Crella's Crozier (item_crellas_crozier) в Полу-важные, в комбо и при выносе в Engorge
-- en: Fixed Unit Controller: courier is no longer controlled in combo or moved to cursor
-- en: Removed situational items from Items Usage (Wand, Stick, Faerie Fire, Holy Locket, Pavise)
-- en: Added Crella's Crozier (item_crellas_crozier) to Semi-Important, combo, and Engorge pull escape
-- ver: 1.3.0
-- ru: Добавлены Caduceus, Force Staff, Glimmer Cape, Lotus Orb, Pavise, Holy Locket, Wand, Stick, Faerie Fire, Ghost, Cyclone, Wind Waker, Refresher
-- ru: Ускорено комбо: мгновенная связка предметов без пауз через персональный анти-спам combat.item_cd
-- ru: Добавлена защита от отмены кастпойнта через Ability.IsInAbilityPhase
-- ru: Caduceus и Force Staff поддержаны в Linken Breaker, режиме оттолкнуть/догнать и при выносе в Engorge
-- en: Added Caduceus, Force Staff, Glimmer Cape, Lotus Orb, Pavise, Holy Locket, Wand, Stick, Faerie Fire, Ghost, Cyclone, Wind Waker, Refresher
-- en: Faster combo chaining with per-item anti-spam combat.item_cd instead of stalling the whole combo
-- en: Added cast-point cancellation protection via Ability.IsInAbilityPhase
-- en: Supported Caduceus and Force Staff in Linken Breaker, push/chase modes, and Engorge pull escape
-- ver: 1.2.0
-- ru: Исправлен Hurricane Pike: в режиме Оттолкнуть тратит все заряды атак без сближения, в Догнать толкает себя к цели
-- ru: Контроллер юнитов теперь ведёт всех подконтрольных юнитов к курсору, если цели нет
-- ru: Добавлены командные сейв/хил предметы: Glimmer Cape, Solar Crest/Pavise, Lotus Orb, Holy Locket/Wand
-- en: Fixed Hurricane Pike: Push spends all bonus range attacks without chasing, Chase pushes self toward target
-- en: Unit Controller now moves controlled summons together to cursor when there is no target
-- en: Added team save/heal items: Glimmer Cape, Solar Crest/Pavise, Lotus Orb, Holy Locket/Wand
-- ver: 1.1.2
-- ru: Исправлена проверка радиуса Eldritch Grasp (tentacle_range вместо latch_range + запас на задержку)
-- en: Fixed Eldritch Grasp hit radius check (tentacle_range instead of latch_range + delay margin)
-- ver: 1.1.1
-- ru: Исправлено отслеживание цели во время Shriek of Shuggoth (3-й скилл)
-- ru: Ускорено наведение (20 Гц) и учтено время полёта луча при предикте
-- en: Fixed target tracking during Shriek of Shuggoth (3rd spell)
-- en: Faster aim updates (20 Hz) with projectile travel-time prediction
-- ver: 1.1.0
-- ru: Поиск цели переведён на радиус от курсора с гистерезисом в режиме Фиксации
-- ru: Исправлен каст Shriek of Shuggoth (NO_TARGET) во время Howling Mass и спам в логе
-- ru: Добавлены предметы для быстрого выноса врагов к союзникам/фонтану в Engorge
-- ru: Учтён пинг в задержках приказов для устранения двойных кастов и убран лишний код
-- en: Switched target search to cursor-centered radius with Lock-mode hysteresis
-- en: Fixed Shriek of Shuggoth (NO_TARGET) cast during Howling Mass and log spam
-- en: Added pull/escape items to carry engorged enemies to allies or fountain
-- en: Added latency compensation to order delay to stop double-casts and cleaned dead keys
-- ver: 1.0.1
-- ru: Исправлены баги с поиском цели на низком радиусе и отображением панели Что нового?
-- ru: Улучшена логика комбо, переката в Howling Mass и утаскивания после Engorge
-- ru: Полная синхронизация панели с темой чита, прозрачностью и Menu Blur Factor
-- ru: Добавлено переключение истории версий прямо в панели Что нового?
-- en: Fixed target search at low radius and What's new panel layout
-- en: Improved combo logic, Howling Mass rolling, and Engorge pull behavior
-- en: Full panel sync with cheat theme colors, opacity, and Menu Blur Factor
-- en: Added version history navigation inside What's new panel
-- ver: 1.0.0
-- ru: Первый релиз Bex: меню, раздельный порядок скиллов вне и во время ульты
-- ru: Предметы, Linken/Lotus breaker, Hit & Run, кайтинг и контроль юнитов
-- ru: HUD-индикаторы с переключением ЛКМ/СКМ и автообновление через GitHub
-- en: Initial Bex release: menu, separate spell order outside and during ultimate
-- en: Items, Linken/Lotus breaker, Hit & Run, kiting, and unit controller
-- en: HUD indicators with LMB/MMB toggle and GitHub auto-updater
-- CHANGELOG_END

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
		bex_grp_hero = "Hero Settings",
		bex_enable = "Enable",
		bex_gear_enable = "Extra",
		bex_combo_in_reflect = "Combo into damage return",
		bex_combo_key = "Combo Key",
		bex_bind_name = "Bex",
		bex_abilities = "Abilities",
		bex_lbl_spells = "Ability Settings",
		bex_gear_spells = "Ability Settings",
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
		bex_items_extra = "Additional Items",
		bex_items_neutral = "Neutral Items",
		bex_distance_from_target = "Distance from Target",
		bex_hurricane_mode = "Hurricane Pike Mode",
		bex_hurricane_push = "Push enemy",
		bex_hurricane_chase = "Chase target",

		bex_lbl_team = "Team Items",
		bex_gear_team = "Team Items",
		bex_team_pipe = "Pipe of Insight (allies)",
		bex_team_crimson = "Crimson Guard (allies)",
		bex_team_greaves = "Mek / Greaves (allies)",
		bex_team_bearing = "Boots of Bearing (allies)",
		bex_team_shivas = "Shiva's Guard (enemies)",
		bex_team_glimmer_hp = "Glimmer Cape (ally HP)",
		bex_team_solar_hp = "Solar Crest / Pavise (ally HP)",
		bex_team_lotus = "Lotus Orb (ally save)",
		bex_team_locket_hp = "Holy Locket / Wand (HP)",

		bex_lbl_cond = "Items Conditions",
		bex_gear_cond = "Items Conditions",
		bex_attack_invis = "Only Attack when Active",
		bex_smart_nullifier = "Smart use",
		bex_brick_mode = "Brick Mode",
		bex_brick_always = "Always use",
		bex_brick_wait = "Wait for Ready Barriers",
		bex_brick_active = "Active Barrier Only",
		bex_use_in_stun = "Use in Stun",
		bex_satanic_hp = "If HP lower than",
		bex_bloodstone_hp = "If HP lower than",
		bex_soul_ring_hp = "If HP bigger than",
		bex_refresher_enable = "Use Refresher",
		bex_gear_refresher = "Refresher Conditions",
		bex_refresher_spells = "Spells on CD",
		bex_refresher_enemies = "Min enemies",
		bex_refresher_hp = "If HP lower than",
		bex_refresher_min_mana = "Min mana",
		bex_tip_refresher = "Uses Refresher when all enabled learned spells are on cooldown",

		bex_lbl_linken = "Linken Breaker",
		bex_gear_linken = "Linken Breaker",
		bex_break_lotus = "Include Mirror Shield",
		bex_linken = "Breaker Priority",

		bex_grp_target = "Target Selector",
		bex_target_style = "Style",
		bex_target_style_free = "Free",
		bex_target_style_locked = "Locked",
		bex_target_mode = "Target priority",
		bex_target_mode_cursor = "Cursor target first",
		bex_target_mode_closest = "Closest enemy",
		bex_target_mode_lowest = "Lowest HP enemy",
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
		bex_move_to_cursor = "Move to cursor",
		bex_include_units = "Include units",
		bex_unsafe_target = "Unsafe target selection",
		bex_debug = "Debug logs",

		bex_grp_units = "Units Controller",
		bex_units_in_combo = "Units in combo",
		bex_gear_units_range = "Units search range",
		bex_units_search_range = "Search range",
		bex_unit_abilities = "Abilities",
		bex_bodyblock = "Bodyblock enemies in combo",
		bex_gear_bodyblock = "Bodyblock enemies in combo",
		bex_surround_enemy = "Surround enemy",

		bex_grp_hnr = "Hit & Run",
		bex_hnr_enable = "Enabled",
		bex_auto_attack = "Attack in combo",
		bex_move_style = "Move style",
		bex_move_none = "Don't move",
		bex_move_enemy = "To enemy",
		bex_move_cursor = "To cursor",
		bex_no_target_move = "If no target",
		bex_no_target_none = "Don't move",
		bex_no_target_cursor = "Move to cursor",
		bex_keep_distance = "Keep distance",
		bex_gear_keep_distance = "Keep distance",
		bex_min_move_distance = "Min move distance",
		bex_kiting = "Kiting",

		bex_grp_ind = "Abilities & Items Indicator",
		bex_show_ability_ind = "Abilities indicator",
		bex_show_item_ind = "Items indicator",
		bex_lbl_hotkeys = "Toggle hotkeys",
		bex_gear_hotkeys = "Toggle hotkeys",
		bex_ind_lmb_toggle = "LMB for ON/OFF",
		bex_ind_mmb_toggle = "Mouse wheel on icon",

		bex_ind_on = "On",
		bex_ind_off = "Off",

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

		bex_tip_reflect = "Keeps running combo against Blade Mail\nand other damage return effects",
		bex_tip_cosmic_predict = "Leads Cosmic Horrors using projectile\ntravel time (0.75s) and target velocity",
		bex_tip_grasp_target = "Friendly unit to cast Eldritch Grasp on\n(enemies are pulled toward that unit)",
		bex_tip_shriek_turn = "Turns Shriek smoothly toward the target\nwhile channeling",
		bex_tip_tendril_enemies = "Minimum enemies within 800 range\nto place Scepter Tendril",
		bex_tip_ult_enemies = "Minimum enemies nearby to cast Howling Mass\n(works with OR logic alongside HP threshold)",
		bex_tip_ult_hp = "Casts Howling Mass when Bex HP is below this\n(works with OR logic alongside min enemies)",
		bex_tip_engorge_enemies = "Minimum enemies in 350 radius\nto cast Engorge during ultimate",
		bex_tip_distance = "Blink landing offset relative to attack range\n(negative is closer, positive is farther)",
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
		bex_tip_surround = "Spreads controlled units around the target\ninstead of stacking on one point",
		bex_tip_hnr = "Moves between auto-attacks to chase\nor hold position during combo",
		bex_tip_keep_distance = "Percent of attack range the hero tries\nto maintain from the target",
		bex_tip_min_move_dist = "Skips move orders shorter than\nthis distance to reduce jitter",
		bex_tip_kiting = "Steps away during attack cooldown\ninstead of closing in on the target",
		bex_tip_ability_ind = "Draws On/Off pills over Bex ability icons\non the HUD",
		bex_tip_item_ind = "Draws On/Off pills over inventory\nand neutral item slots on the HUD",
		bex_tip_team_glimmer = "Casts Glimmer Cape on the lowest-HP ally below threshold (0% = off)",
		bex_tip_team_solar = "Casts Solar Crest or Pavise on the lowest-HP ally below threshold (0% = off)",
		bex_tip_team_lotus = "Casts Lotus Orb on a silenced, rooted, or low-HP ally hero",
		bex_tip_team_locket = "Uses Holy Locket on a low-HP ally or Wand/Stick on self (0% = off)",
		bex_tip_order_normal = "Spell order and toggles outside Howling Mass;\ndrag icons to reorder priority",
		bex_tip_order_ult = "Spell order and toggles during Howling Mass;\ndrag icons to reorder priority",
	},
	ru = {
		bex_grp_hero = "Настройки героя",
		bex_enable = "Включить",
		bex_gear_enable = "Дополнительно",
		bex_combo_in_reflect = "Комбо в возврат урона",
		bex_combo_key = "Клавиша комбо",
		bex_bind_name = "Bex",
		bex_abilities = "Способности",
		bex_lbl_spells = "Настройки способностей",
		bex_gear_spells = "Настройки способностей",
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
		bex_items_extra = "Дополнительные предметы",
		bex_items_neutral = "Нейтральные предметы",
		bex_distance_from_target = "Расстояние от цели",
		bex_hurricane_mode = "Режим Hurricane Pike",
		bex_hurricane_push = "Оттолкнуть врага",
		bex_hurricane_chase = "Догнать цель",

		bex_lbl_team = "Командные предметы",
		bex_gear_team = "Командные предметы",
		bex_team_pipe = "Pipe of Insight (союзники)",
		bex_team_crimson = "Crimson Guard (союзники)",
		bex_team_greaves = "Mek / Greaves (союзники)",
		bex_team_bearing = "Boots of Bearing (союзники)",
		bex_team_shivas = "Shiva's Guard (враги)",
		bex_team_glimmer_hp = "Glimmer Cape (HP союзника)",
		bex_team_solar_hp = "Solar Crest / Pavise (HP союзника)",
		bex_team_lotus = "Lotus Orb (сейв союзника)",
		bex_team_locket_hp = "Holy Locket / Wand (HP)",

		bex_lbl_cond = "Условия предметов",
		bex_gear_cond = "Условия предметов",
		bex_attack_invis = "Атаковать только при включенном",
		bex_smart_nullifier = "Умное использование",
		bex_brick_mode = "Режим Brick",
		bex_brick_always = "Использовать всегда",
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

		bex_lbl_linken = "Сбитие Linken",
		bex_gear_linken = "Сбитие Linken",
		bex_break_lotus = "Учитывать Mirror Shield",
		bex_linken = "Приоритет сбития",

		bex_grp_target = "Выбор цели",
		bex_target_style = "Стиль",
		bex_target_style_free = "Свободный",
		bex_target_style_locked = "Фиксация",
		bex_target_mode = "Приоритет цели",
		bex_target_mode_cursor = "Сначала у курсора",
		bex_target_mode_closest = "Ближайший враг",
		bex_target_mode_lowest = "Меньше всего HP",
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
		bex_move_to_cursor = "Перемещение к курсору",
		bex_include_units = "Работает на",
		bex_unsafe_target = "Небезопасный выбор",
		bex_debug = "Логи отладки",

		bex_grp_units = "Контроллер юнитов",
		bex_units_in_combo = "Юниты в комбо",
		bex_gear_units_range = "Юниты в комбо",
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
		bex_no_target_none = "Не двигаться",
		bex_no_target_cursor = "Перемещение к курсору",
		bex_keep_distance = "Сохранять дистанцию",
		bex_gear_keep_distance = "Сохранять дистанцию",
		bex_min_move_distance = "Мин. дистанция движения",
		bex_kiting = "Кайтинг",

		bex_grp_ind = "Индикаторы способностей и предметов",
		bex_show_ability_ind = "Индикатор способностей",
		bex_show_item_ind = "Индикатор предметов",
		bex_lbl_hotkeys = "Горячие клавиши",
		bex_gear_hotkeys = "Горячие клавиши",
		bex_ind_lmb_toggle = 'ЛКМ для "ВКЛ/ВЫКЛ"',
		bex_ind_mmb_toggle = "Колесом мыши по иконке",

		bex_ind_on = "Вкл",
		bex_ind_off = "Выкл",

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

		bex_tip_reflect = "Не останавливает комбо против Blade Mail\nи других эффектов возврата урона",
		bex_tip_cosmic_predict = "Бросает Cosmic Horrors на упреждение\nс учётом полёта (0.75 с) и скорости цели",
		bex_tip_grasp_target = "Союзная цель для Eldritch Grasp\n(врагов притягивает к этому юниту)",
		bex_tip_shriek_turn = "Плавно поворачивает Shriek вслед за целью\nво время применения",
		bex_tip_tendril_enemies = "Минимум врагов в радиусе 800\nдля установки щупальца с Аганимом",
		bex_tip_ult_enemies = "Минимум врагов рядом для Howling Mass\n(достаточно любого из условий: враги или HP)",
		bex_tip_ult_hp = "Нажимает ульту если HP Bex ниже порога\n(достаточно любого из условий: враги или HP)",
		bex_tip_engorge_enemies = "Минимум врагов в радиусе 350\nдля нажатия Engorge во время ульты",
		bex_tip_distance = "Смещение точки прыжка относительно дальности атаки\n(минус ближе, плюс дальше)",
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
		bex_tip_surround = "Распределяет юнитов вокруг цели,\nа не в одну точку спереди",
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

local HERO_NAME = "npc_dota_hero_bex"
local HERO_TAB = "Bex"
local HERO_ID = 150

local BEX_ABILITIES = {
	{ id = "bex_cosmic_horrors", enabled = true },
	{ id = "bex_eldritch_grasp", enabled = true },
	{ id = "bex_shriek", enabled = true },
	{ id = "bex_tendril", enabled = true },
	{ id = "bex_howling_mass", enabled = false },
	{ id = "bex_engorge", enabled = true },
}

local DEFAULT_ITEMS = {
	important = {
		"item_black_king_bar", "item_sheepstick", "item_nullifier", "item_abyssal_blade",
		"item_orchid", "item_bloodthorn", "item_satanic", "item_blink", "item_fallen_sky",
		"item_cyclone", "item_wind_waker",
	},
	semi = {
		"item_bloodstone", "item_heavens_halberd", "item_shivas_guard", "item_gungir",
		"item_harpoon", "item_skypiercer", "item_veil_of_discord", "item_ethereal_blade",
		"item_dagon", "item_rod_of_atos", "item_crellas_crozier",
	},
	other = {
		"item_diffusal_blade", "item_disperser", "item_manta", "item_armlet",
		"item_mask_of_madness", "item_phase_boots", "item_blade_mail", "item_starforge",
		"item_invis_sword", "item_silver_edge", "item_berserkers_sabatons",
		"item_meteor_hammer", "item_mjollnir", "item_blood_grenade", "item_bloodslinger",
		"item_refresher", "item_ghost",
	},
	extra = {
		"item_soul_ring", "item_hurricane_pike", "item_force_staff", "item_caduceus",
		"item_ancient_janggo", "item_boots_of_bearing", "item_solar_crest",
		"item_glimmer_cape", "item_lotus_orb", "item_crimson_guard", "item_pipe",
		"item_mekansm", "item_urn_of_shadows", "item_spirit_vessel",
		"item_essence_distiller", "item_guardian_greaves",
	},
	neutral = {
		"item_jidi_pollen_bag", "item_polliwog_charm", "item_riftshadow_prism",
		"item_crippling_crossbow", "item_kobold_cup", "item_minotaur_horn",
		"item_heavy_blade", "item_brick", "item_ash_legion_shield", "item_demonicon",
		"item_idol_of_screeauk",
	},
	breakers = {
		"item_diffusal_blade", "item_disperser", "item_hurricane_pike", "item_force_staff",
		"item_caduceus", "item_rod_of_atos", "item_gungir", "item_dagon",
		"item_ethereal_blade", "item_harpoon", "item_heavens_halberd", "item_cyclone",
		"item_wind_waker", "item_orchid", "item_nullifier", "item_sheepstick",
		"item_bloodthorn", "item_abyssal_blade",
	},
}

local DEFAULT_OFF = {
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
}

local DEFAULT_BREAKER_OFF = {
	item_heavens_halberd = true,
	item_cyclone = true,
	item_wind_waker = true,
	item_orchid = true,
	item_nullifier = true,
	item_sheepstick = true,
	item_bloodthorn = true,
	item_abyssal_blade = true,
	item_harpoon = true,
}

local UNIT_ABILITIES = {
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
}

local function ability_icon(name)
	return "panorama/images/spellicons/" .. name .. "_png.vtex_c"
end

local function item_icon(name)
	return "panorama/images/items/" .. name:gsub("^item_", "") .. "_png.vtex_c"
end

local HERO_ICON = "panorama/images/heroes/icons/" .. HERO_NAME .. "_png.vtex_c"
local HERO_PORTRAIT = "panorama/images/heroes/" .. HERO_NAME .. "_png.vtex_c"

local function ability_rows(list)
	local out = {}
	for i = 1, #list do
		local a = list[i]
		out[i] = { a.id, ability_icon(a.id), a.enabled }
	end
	return out
end

local function item_rows(names, off_map)
	local out = {}
	for i = 1, #names do
		local n = names[i]
		out[i] = { n, item_icon(n), not (off_map and off_map[n]) }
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

do
	local hero_tab = UI.Find("Heroes", "Hero List", HERO_TAB)
	if not hero_tab then
		hero_tab = UI.Create("Heroes", "Hero List", HERO_TAB)
	end
	hero_tab:Image(HERO_ICON)
	hero_tab:LinkHero(Engine.GetHeroIDByName(HERO_NAME) or HERO_ID, Enum.Attributes.DOTA_ATTRIBUTE_INTELLECT)

	local main_tab = hero_tab:Create("Основные настройки")
	local left = main_tab:Create("bex_grp_hero", Enum.GroupSide.Left)
	local right = main_tab:Create("bex_grp_items", Enum.GroupSide.Right)

	local extra_tab = hero_tab:Create("Индивидуальная настройка")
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

	for i = 1, #BEX_ABILITIES do
		ui._spell_ids[BEX_ABILITIES[i].id] = true
	end
	ui.abilities = left:MultiSelect("bex_abilities", ability_rows(BEX_ABILITIES), true)
	ui.abilities:Icon("\u{f890}")
	ui.abilities:DragAllowed(true)
	ui.abilities:ToolTip("bex_tip_order_normal")

	local lbl_spells = left:Label("bex_lbl_spells", "\u{f890}")
	local g_spells = lbl_spells:Gear("bex_gear_spells")

	local lbl_normal = g_spells:Label("bex_order_normal", "\u{f890}")
	local g_normal = lbl_normal:Gear("bex_order_normal")

	ui.cosmic_predict = g_normal:Switch("bex_cosmic_predict", true, "\u{f05b}")
	ui.cosmic_predict:ToolTip("bex_tip_cosmic_predict")
	ui.cosmic_predict:Image(ability_icon("bex_cosmic_horrors"))
	ui.grasp_target = g_normal:Combo("bex_grasp_target", {
		"bex_grasp_nearest_unit",
		"bex_grasp_self",
		"bex_grasp_nearest_ally",
		"bex_grasp_closest_to_target",
	}, 0)
	ui.grasp_target:ToolTip("bex_tip_grasp_target")
	ui.grasp_target:Image(ability_icon("bex_eldritch_grasp"))
	ui.shriek_turn = g_normal:Switch("bex_shriek_turn", true, "\u{f01e}")
	ui.shriek_turn:ToolTip("bex_tip_shriek_turn")
	ui.shriek_turn:Image(ability_icon("bex_shriek"))
	ui.shriek_stop = g_normal:Switch("bex_shriek_stop", false, "\u{f28d}")
	ui.shriek_stop:ToolTip("bex_shriek_stop_tip")
	ui.shriek_stop:Image(ability_icon("bex_shriek"))
	ui.tendril_enemies = g_normal:Slider("bex_tendril_enemies", 1, 5, 1, "%d")
	ui.tendril_enemies:ToolTip("bex_tip_tendril_enemies")
	ui.tendril_enemies:Image(ability_icon("bex_tendril"))
	ui.ult_enemies = g_normal:Slider("bex_ult_enemies", 1, 5, 2, "%d")
	ui.ult_enemies:ToolTip("bex_tip_ult_enemies")
	ui.ult_enemies:Image(ability_icon("bex_howling_mass"))
	ui.ult_hp = g_normal:Slider("bex_ult_hp", 10, 100, 85, "%d%%")
	ui.ult_hp:ToolTip("bex_tip_ult_hp")
	ui.ult_hp:Image(ability_icon("bex_howling_mass"))

	local lbl_ult = g_spells:Label("bex_order_ult", "\u{f890}")
	lbl_ult:Image(ability_icon("bex_howling_mass"))
	local g_ult = lbl_ult:Gear("bex_order_ult")
	ui.order_ult = g_ult:MultiSelect("bex_ult_spell_order", {
		{ "bex_engorge", ability_icon("bex_engorge"), true },
		{ "bex_tendril", ability_icon("bex_tendril"), true },
		{ "bex_eldritch_grasp", ability_icon("bex_eldritch_grasp"), true },
		{ "bex_cosmic_horrors", ability_icon("bex_cosmic_horrors"), true },
		{ "bex_shriek", ability_icon("bex_shriek"), true },
	}, true)
	ui.order_ult:ToolTip("bex_tip_order_ult")
	ui.order_ult:Icon("\u{f890}")
	ui.order_ult:DragAllowed(true)

	ui.engorge_enemies = g_ult:Slider("bex_engorge_enemies", 1, 5, 1, "%d")
	ui.engorge_enemies:ToolTip("bex_tip_engorge_enemies")
	ui.engorge_enemies:Image(ability_icon("bex_engorge"))
	ui.ult_cosmic_predict = g_ult:Switch("bex_cosmic_predict", true, "\u{f05b}")
	ui.ult_cosmic_predict:ToolTip("bex_tip_cosmic_predict")
	ui.ult_cosmic_predict:Image(ability_icon("bex_cosmic_horrors"))
	ui.ult_grasp_target = g_ult:Combo("bex_grasp_target", {
		"bex_grasp_nearest_unit",
		"bex_grasp_self",
		"bex_grasp_nearest_ally",
		"bex_grasp_closest_to_target",
	}, 0)
	ui.ult_grasp_target:ToolTip("bex_tip_grasp_target")
	ui.ult_grasp_target:Image(ability_icon("bex_eldritch_grasp"))
	ui.ult_tendril_enemies = g_ult:Slider("bex_tendril_enemies", 1, 5, 1, "%d")
	ui.ult_tendril_enemies:ToolTip("bex_tip_tendril_enemies")
	ui.ult_tendril_enemies:Image(ability_icon("bex_tendril"))

	local lbl_usage = right:Label("bex_lbl_usage", "\u{e196}")
	local g_usage = lbl_usage:Gear("bex_gear_usage")
	ui.items_important = g_usage:MultiSelect("bex_items_important", item_rows(DEFAULT_ITEMS.important, DEFAULT_OFF), true)
	ui.items_semi = g_usage:MultiSelect("bex_items_semi", item_rows(DEFAULT_ITEMS.semi, DEFAULT_OFF), true)
	ui.items_other = g_usage:MultiSelect("bex_items_other", item_rows(DEFAULT_ITEMS.other, DEFAULT_OFF), true)
	ui.items_extra = g_usage:MultiSelect("bex_items_extra", item_rows(DEFAULT_ITEMS.extra, DEFAULT_OFF), true)
	ui.items_neutral = g_usage:MultiSelect("bex_items_neutral", item_rows(DEFAULT_ITEMS.neutral, DEFAULT_OFF), true)
	ui.distance_from_target = g_usage:Slider("bex_distance_from_target", -100, 100, 1, function()
		return localization.GetLanguage() == "ru" and "АТК %d%%" or "ATK %d%%"
	end)
	ui.distance_from_target:ToolTip("bex_tip_distance")
	ui.distance_from_target:Image(item_icon("item_blink"))
	ui.hurricane_mode = g_usage:Combo("bex_hurricane_mode", {
		"bex_hurricane_push",
		"bex_hurricane_chase",
	}, 0)
	ui.hurricane_mode:ToolTip("bex_tip_hurricane")
	ui.hurricane_mode:Image(item_icon("item_hurricane_pike"))

	local function register_owner(widget, names)
		for i = 1, #names do
			ui._item_owner[names[i]] = widget
		end
	end
	register_owner(ui.items_important, DEFAULT_ITEMS.important)
	register_owner(ui.items_semi, DEFAULT_ITEMS.semi)
	register_owner(ui.items_other, DEFAULT_ITEMS.other)
	register_owner(ui.items_extra, DEFAULT_ITEMS.extra)
	register_owner(ui.items_neutral, DEFAULT_ITEMS.neutral)

	local lbl_team = right:Label("bex_lbl_team", "\u{e05c}")
	local g_team = lbl_team:Gear("bex_gear_team")
	ui.team_pipe = g_team:Slider("bex_team_pipe", 1, 5, 2, "%d")
	ui.team_crimson = g_team:Slider("bex_team_crimson", 1, 5, 2, "%d")
	ui.team_greaves = g_team:Slider("bex_team_greaves", 1, 5, 2, "%d")
	ui.team_bearing = g_team:Slider("bex_team_bearing", 1, 5, 2, "%d")
	ui.team_shivas = g_team:Slider("bex_team_shivas", 1, 5, 2, "%d")
	ui.team_glimmer_hp = g_team:Slider("bex_team_glimmer_hp", 0, 100, 40, "%d%%")
	ui.team_solar_hp = g_team:Slider("bex_team_solar_hp", 0, 100, 55, "%d%%")
	ui.team_lotus = g_team:Switch("bex_team_lotus", true, "\u{f0e2}")
	ui.team_locket_hp = g_team:Slider("bex_team_locket_hp", 0, 100, 45, "%d%%")
	ui.team_pipe:Image(item_icon("item_pipe"))
	ui.team_crimson:Image(item_icon("item_crimson_guard"))
	ui.team_greaves:Image(item_icon("item_guardian_greaves"))
	ui.team_bearing:Image(item_icon("item_boots_of_bearing"))
	ui.team_shivas:Image(item_icon("item_shivas_guard"))
	ui.team_glimmer_hp:Image(item_icon("item_glimmer_cape"))
	ui.team_glimmer_hp:ToolTip("bex_tip_team_glimmer")
	ui.team_solar_hp:Image(item_icon("item_solar_crest"))
	ui.team_solar_hp:ToolTip("bex_tip_team_solar")
	ui.team_lotus:Image(item_icon("item_lotus_orb"))
	ui.team_lotus:ToolTip("bex_tip_team_lotus")
	ui.team_locket_hp:Image(item_icon("item_holy_locket"))
	ui.team_locket_hp:ToolTip("bex_tip_team_locket")

	local lbl_cond = right:Label("bex_lbl_cond", "\u{f1de}")
	local g_cond = lbl_cond:Gear("bex_gear_cond")
	ui.attack_invis = g_cond:MultiSelect("bex_attack_invis", {
		{ "modifier_item_silver_edge_windwalk", item_icon("item_silver_edge"), true },
		{ "modifier_item_invisibility_edge_windwalk", item_icon("item_invis_sword"), false },
		{ "modifier_bounty_hunter_wind_walk", ability_icon("bounty_hunter_wind_walk"), true },
		{ "all_invis", item_icon("item_shadow_amulet"), false },
	}, true)
	ui.attack_invis:ToolTip("bex_tip_attack_invis")
	ui.attack_invis:Icon("\u{f254}")
	ui.smart_nullifier = g_cond:Switch("bex_smart_nullifier", true, "\u{f00c}")
	ui.smart_nullifier:ToolTip("bex_tip_smart_nullifier")
	ui.smart_nullifier:Image(item_icon("item_nullifier"))
	ui.brick_mode = g_cond:Combo("bex_brick_mode", {
		"bex_brick_always",
		"bex_brick_wait",
		"bex_brick_active",
	}, 1)
	ui.brick_mode:ToolTip("bex_tip_brick_mode")
	ui.brick_mode:Image(item_icon("item_brick"))
	ui.use_in_stun = g_cond:MultiSelect("bex_use_in_stun", {
		{ "item_bloodthorn", item_icon("item_bloodthorn"), true },
		{ "item_orchid", item_icon("item_orchid"), false },
	}, false)
	ui.use_in_stun:ToolTip("bex_tip_use_in_stun")
	ui.use_in_stun:Icon("\u{e3a5}")
	ui.satanic_hp = g_cond:Slider("bex_satanic_hp", 1, 100, 25, "%d%%")
	ui.satanic_hp:Image(item_icon("item_satanic"))
	ui.bloodstone_hp = g_cond:Slider("bex_bloodstone_hp", 1, 100, 25, "%d%%")
	ui.bloodstone_hp:Image(item_icon("item_bloodstone"))
	ui.soul_ring_hp = g_cond:Slider("bex_soul_ring_hp", 1, 100, 30, "%d%%")
	ui.soul_ring_hp:Image(item_icon("item_soul_ring"))

	local lbl_linken = right:Label("bex_lbl_linken", "\u{f09c}")
	lbl_linken:Image(item_icon("item_sphere"))
	local g_linken = lbl_linken:Gear("bex_gear_linken")
	ui.break_lotus = g_linken:Switch("bex_break_lotus", true, "\u{f0e2}")
	ui.break_lotus:ToolTip("bex_tip_break_lotus")
	ui.linken = g_linken:MultiSelect("bex_linken", item_rows(DEFAULT_ITEMS.breakers, DEFAULT_BREAKER_OFF), true)
	ui.linken:ToolTip("bex_tip_linken")
	ui.linken:DragAllowed(true)

	ui.refresher_enable = right:Switch("bex_refresher_enable", false)
	ui.refresher_enable:Image(item_icon("item_refresher"))
	ui.refresher_enable:ToolTip("bex_tip_refresher")
	local g_refresher = ui.refresher_enable:Gear("bex_gear_refresher")
	ui.refresher_spells = g_refresher:MultiSelect("bex_refresher_spells", {
		{ "bex_howling_mass", ability_icon("bex_howling_mass"), true },
		{ "bex_cosmic_horrors", ability_icon("bex_cosmic_horrors"), true },
		{ "bex_eldritch_grasp", ability_icon("bex_eldritch_grasp"), false },
		{ "bex_shriek", ability_icon("bex_shriek"), false },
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
	ui.move_to_cursor = target_grp:Switch("bex_move_to_cursor", true, "\u{f245}")
	ui.move_to_cursor:ToolTip("bex_tip_move_to_cursor")
	ui.include_units = target_grp:MultiSelect("bex_include_units", {
		{ "lone_druid_spirit_bear", ability_icon("lone_druid_spirit_bear"), true },
		{ "arc_warden_tempest_double", ability_icon("arc_warden_tempest_double"), true },
		{ "vengefulspirit_command_aura", ability_icon("vengefulspirit_command_aura"), true },
	}, false)
	ui.include_units:ToolTip("bex_tip_include_units")
	ui.include_units:Icon("\u{f509}")
	ui.unsafe_target = target_grp:Switch("bex_unsafe_target", true, "\u{f188}")
	ui.unsafe_target:ToolTip("bex_tip_unsafe_target")
	ui.unsafe_target:Unsafe(true)

	ui.units_in_combo = units_grp:MultiCombo("bex_units_in_combo", {
		"Heroes",
		"Illusions",
		"Creeps",
	}, { "Heroes", "Illusions", "Creeps" })
	ui.units_in_combo:ToolTip("bex_tip_units_in_combo")
	ui.units_in_combo:Icon("\u{f0c0}")
	local g_units_range = ui.units_in_combo:Gear("bex_gear_units_range")
	ui.units_search_range = g_units_range:Slider("bex_units_search_range", 400, 2500, 1500, "%d")
	ui.units_search_range:Icon("\u{e024}")

	local unit_ab_rows = {}
	for i = 1, #UNIT_ABILITIES do
		local entry = UNIT_ABILITIES[i]
		unit_ab_rows[i] = { entry.id, ability_icon(entry.tex), true }
	end
	ui.unit_abilities = units_grp:MultiSelect("bex_unit_abilities", unit_ab_rows, false)
	ui.unit_abilities:Icon("\u{f890}")

	ui.bodyblock = units_grp:Switch("bex_bodyblock", true, "\u{f554}")
	ui.bodyblock:ToolTip("bex_tip_bodyblock")
	local g_bodyblock = ui.bodyblock:Gear("bex_gear_bodyblock")
	ui.surround_enemy = g_bodyblock:Switch("bex_surround_enemy", false, "\u{f0c0}")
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
	ui.no_target_move:Icon("\u{f6b9}")
	ui.keep_distance = hnr_grp:Slider("bex_keep_distance", 0, 100, 95, "%d%%")
	ui.keep_distance:ToolTip("bex_tip_keep_distance")
	ui.keep_distance:Icon("\u{f337}")
	local g_keep_dist = ui.keep_distance:Gear("bex_gear_keep_distance")
	ui.min_move_distance = g_keep_dist:Slider("bex_min_move_distance", 0, 150, 25, "%d")
	ui.min_move_distance:ToolTip("bex_tip_min_move_dist")
	ui.min_move_distance:Icon("\u{f337}")
	ui.kiting = hnr_grp:Switch("bex_kiting", false, "\u{f554}")
	ui.kiting:ToolTip("bex_tip_kiting")

	ui.show_ability_ind = ind_grp:Switch("bex_show_ability_ind", true, "\u{f890}")
	ui.show_ability_ind:ToolTip("bex_tip_ability_ind")
	ui.show_item_ind = ind_grp:Switch("bex_show_item_ind", true, "\u{f71c}")
	ui.show_item_ind:ToolTip("bex_tip_item_ind")
	local lbl_hotkeys = ind_grp:Label("bex_lbl_hotkeys", "\u{e1c1}")
	local g_hotkeys = lbl_hotkeys:Gear("bex_gear_hotkeys")
	ui.ind_lmb_toggle = g_hotkeys:Switch("bex_ind_lmb_toggle", true, "\u{f205}")
	ui.ind_mmb_toggle = g_hotkeys:Switch("bex_ind_mmb_toggle", true, "\u{f245}")

	local update_tab = hero_tab:Create("Обновление")
	local upd_grp = update_tab:Create("bex_grp_update", Enum.GroupSide.Left)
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
	end)

	ui._lockable = {
		ui.combo_in_reflect, ui.debug,
		ui.combo_key, ui.abilities,
		lbl_spells, lbl_normal, lbl_ult, ui.order_ult, ui.cosmic_predict, ui.grasp_target, ui.shriek_turn, ui.shriek_stop,
		ui.tendril_enemies, ui.ult_enemies, ui.ult_hp, ui.engorge_enemies,
		ui.ult_cosmic_predict, ui.ult_grasp_target, ui.ult_tendril_enemies,
		lbl_usage, ui.items_important, ui.items_semi, ui.items_other, ui.items_extra, ui.items_neutral,
		ui.distance_from_target, ui.hurricane_mode,
		lbl_team, ui.team_pipe, ui.team_crimson, ui.team_greaves, ui.team_bearing, ui.team_shivas,
		ui.team_glimmer_hp, ui.team_solar_hp, ui.team_lotus, ui.team_locket_hp,
		lbl_cond, ui.attack_invis, ui.smart_nullifier, ui.brick_mode, ui.use_in_stun,
		ui.satanic_hp, ui.bloodstone_hp, ui.soul_ring_hp,
		ui.refresher_enable, ui.refresher_spells, ui.refresher_enemies, ui.refresher_hp, ui.refresher_min_mana,
		lbl_linken, ui.break_lotus, ui.linken,
		ui.target_style, ui.target_mode, ui.search_radius, ui.target_indicator,
		ui.target_ind_style, ui.target_ind_effect, ui.target_ind_color,
		ui.move_to_cursor, ui.include_units, ui.unsafe_target,
		ui.units_in_combo, ui.units_search_range, ui.unit_abilities, ui.bodyblock, ui.surround_enemy,
		ui.hit_and_run, ui.auto_attack, ui.move_style, ui.no_target_move,
		ui.keep_distance, ui.min_move_distance, ui.kiting,
		ui.show_ability_ind, ui.show_item_ind, lbl_hotkeys, ui.ind_lmb_toggle, ui.ind_mmb_toggle,
	}
end

local function log(text)
	if ui.debug:Get() then
		Log.Write("[Bex] " .. text)
	end
end

local function refresh_disabled()
	local on = ui.enabled:Get()
	for i = 1, #ui._lockable do
		ui._lockable[i]:Disabled(not on)
	end
end

local function refresh_bind_name()
	ui.combo_key:Properties(L("bex_bind_name"))
end

ui.enabled:SetCallback(refresh_disabled, true)
refresh_bind_name()

local indicator_font = Render.LoadFont("Arial", Enum.FontCreate.FONTFLAG_ANTIALIAS, 700)
local text_size_cache = {}
local hud_cache = { at = 0, w = 0, h = 0, abilities = {}, items = {}, neutral = nil }

local LINE_HEIGHT = 80
local COMBO_LINE_PATHS = {
	[1] = "materials/ensage_ui/particles/target.vpcf",
	[2] = "particles/stranger_move/stranger_move.vpcf",
}
local TARGET_MARK_PATHS = {
	[1] = "particles/particle_get_target/particle_get_target.vpcf",
	[2] = "particles/particle_get_target/particle_get_target_2.vpcf",
	[3] = "particles/particle_get_target/particle_get_target_3.vpcf",
	[4] = "particles/particle_get_target/particle_get_target_5.vpcf",
	[5] = "particles/particle_get_target/particle_get_target_6.vpcf",
}

local state = {
	hero = nil,
	target = nil,
	line_particle = nil,
	mark_particle = nil,
	swallow_key = nil,
}

local function destroy_line_particle()
	if state.line_particle then
		Particle.Destroy(state.line_particle.index)
		state.line_particle = nil
	end
end

local function destroy_mark_particle()
	if state.mark_particle then
		Particle.Destroy(state.mark_particle.index)
		state.mark_particle = nil
	end
end

local function destroy_target_particle()
	destroy_line_particle()
	destroy_mark_particle()
end

local function update_bind_island(visible)
	if ui._bind_island_visible == visible then return end
	ui._bind_island_visible = visible
	ui.combo_key:ShowInBindIsland(visible)
end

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
	meteor_guard_until = 0,
	root_cast_until = 0,
	push_until = 0,
	target_push_until = 0,
	next_target_log = 0,
	shriek_lost_at = nil,
	engorge_cast_until = 0,
	engorge_check_at = 0,
	engorge_cached = false,
	fountain_pos = nil,
	unit_cd = {},
	item_cd = {},
	madness_seen = {},
}

local function clear_match()
	destroy_target_particle()
	update_bind_island(false)
	combat.motion = {}
	combat.next_order = 0
	combat.next_move = 0
	combat.next_attack = 0
	combat.await_attack_until = 0
	combat.next_units = 0
	combat.next_shriek_turn = 0
	combat.next_shriek_cast = 0
	combat.shriek_guard_until = 0
	combat.meteor_guard_until = 0
	combat.root_cast_until = 0
	combat.push_until = 0
	combat.target_push_until = 0
	combat.next_target_log = 0
	combat.shriek_lost_at = nil
	combat.engorge_cast_until = 0
	combat.engorge_check_at = 0
	combat.engorge_cached = false
	combat.fountain_pos = nil
	combat.unit_cd = {}
	combat.item_cd = {}
	combat.madness_seen = {}
	state.hero = nil
	state.target = nil
	state.swallow_key = nil
	ui._indicator_hits = {}
	hud_cache.ready = false
	hud_cache.at = 0
	hud_cache.w = 0
	hud_cache.h = 0
	hud_cache.ab_count = 0
	hud_cache.abilities = {}
	hud_cache.items = {}
	hud_cache.neutral = nil
end

local function is_bex_hero(hero)
	return hero ~= nil and NPC.GetUnitName(hero) == HERO_NAME
end

local function spell_on(name)
	return ui._spell_ids[name] and ui.abilities:Get(name) or false
end

local function item_on(name)
	local widget = ui._item_owner[name]
	return widget ~= nil and widget:Get(name) or false
end

local function dist_xy(ax, ay, bx, by)
	local dx, dy = ax - bx, ay - by
	return math.sqrt(dx * dx + dy * dy)
end

local function dist_entities(a, b)
	local ax, ay = Entity.GetAbsOriginXYZ(a)
	local bx, by = Entity.GetAbsOriginXYZ(b)
	if not ax or not bx then return math.huge end
	return dist_xy(ax, ay, bx, by)
end

local function hp_percent(unit)
	local max_hp = Entity.GetMaxHealth(unit)
	if not max_hp or max_hp <= 0 then return 100 end
	return (Entity.GetHealth(unit) / max_hp) * 100
end

local function select_target(me)
	local radius = ui.search_radius:Get()
	local locked_style = ui.target_style:Get() == 1
	local unsafe = ui.unsafe_target:Get()

	local function is_included_unit(unit)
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

	local function can_pick(unit)
		if not unit or not Entity.IsAlive(unit) or Entity.IsDormant(unit) or not NPC.IsVisible(unit) then
			return false
		end
		if Entity.IsSameTeam(me, unit) then return false end
		if not unsafe and (NPC.HasState(unit, Enum.ModifierState.MODIFIER_STATE_INVULNERABLE)
			or NPC.HasState(unit, Enum.ModifierState.MODIFIER_STATE_OUT_OF_GAME)) then
			local meteor_eul_ok = (item_on("item_starforge") and NPC.GetItem(me, "item_starforge", true) ~= nil)
				or (item_on("item_meteor_hammer") and NPC.GetItem(me, "item_meteor_hammer", true) ~= nil)
			if not (meteor_eul_ok and (NPC.HasModifier(unit, "modifier_eul_cyclone") or NPC.HasModifier(unit, "modifier_wind_waker"))) then
				return false
			end
		end
		if NPC.IsIllusion(unit) then
			return is_included_unit(unit)
		end
		return Entity.IsHero(unit) or is_included_unit(unit)
	end

	local now = GameRules.GetGameTime()
	local debug_on = ui.debug:Get() and now >= combat.next_target_log

	local cursor = Input.GetWorldCursorPos()
	local mx, my, mz = Entity.GetAbsOriginXYZ(me)
	if not mx then return nil end

	local center = cursor or Vector(mx, my, mz)
	local acquire_radius = radius
	if locked_style and state.target and can_pick(state.target) then
		local tx, ty = Entity.GetAbsOriginXYZ(state.target)
		local dist_center = tx and dist_xy(center.x, center.y, tx, ty) or math.huge
		local dist_me = dist_entities(me, state.target)
		if dist_center <= radius + 250 or dist_me <= 1600 then
			return state.target
		end
	end

	local mode = ui.target_mode:Get()
	local enemies = NPCs.InRadius(
		center,
		acquire_radius,
		Entity.GetTeamNum(me),
		Enum.TeamType.TEAM_ENEMY,
		false,
		true
	)

	local best, best_score
	local debug_parts = debug_on and {} or nil
	for i = 1, #enemies do
		local enemy = enemies[i]
		local d_me = dist_entities(me, enemy)
		if can_pick(enemy) then
			local score = d_me
			if mode == 0 and cursor then
				local ex, ey = Entity.GetAbsOriginXYZ(enemy)
				if ex then
					score = dist_xy(cursor.x, cursor.y, ex, ey)
				end
			elseif mode == 2 then
				score = hp_percent(enemy) * 10000 + d_me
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

	if debug_on then
		combat.next_target_log = now + 0.35
		local picked = best and NPC.GetUnitName(best) or "none"
		log(string.format(
			"select: mode=%d style=%d r=%d src=%s found=%d picked=%s [%s]",
			mode, ui.target_style:Get(), radius, cursor and "cursor" or "hero",
			#enemies, picked, table.concat(debug_parts, ", ")
		))
	end

	return best
end

local function update_line_particle(me, target_pos, color)
	local style_index = ui.target_ind_style:Get()
	local path = COMBO_LINE_PATHS[style_index]
	if not path then
		destroy_line_particle()
		return
	end
	local entry = state.line_particle
	if entry and entry.path ~= path then
		destroy_line_particle()
		entry = nil
	end
	if not entry then
		local index = Particle.Create(path, Enum.ParticleAttachment.PATTACH_WORLDORIGIN, me)
		if not index or index == 0 then return end
		entry = { index = index, path = path }
		state.line_particle = entry
	end
	local lift = Vector(0, 0, LINE_HEIGHT)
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

local function update_mark_particle(target, color)
	local mark_index = ui.target_ind_effect:Get()
	local path = TARGET_MARK_PATHS[mark_index]
	if not path then
		destroy_mark_particle()
		return
	end
	local target_index = Entity.GetIndex(target)
	local entry = state.mark_particle
	if entry and (entry.path ~= path or entry.target_index ~= target_index) then
		destroy_mark_particle()
		entry = nil
	end
	if not entry then
		local index = Particle.Create(path, Enum.ParticleAttachment.PATTACH_POINT_FOLLOW, target)
		if not index or index == 0 then return end
		Particle.SetControlPointEnt(index, 1, target, Enum.ParticleAttachment.PATTACH_POINT_FOLLOW, "attach_hitloc", Vector(0, 0, 0), false)
		entry = { index = index, path = path, target_index = target_index }
		state.mark_particle = entry
	end
	Particle.SetControlPoint(entry.index, 2, Vector(color.r, color.g, color.b))
	Particle.SetControlPoint(entry.index, 3, Vector(0, color.a, 0))
end

local function update_target_particle(me, active_target)
	if not ui.enabled:Get() or not ui.target_indicator:Get()
		or not ui.combo_key:IsDown()
		or not me or not Entity.IsAlive(me)
		or not active_target or not Entity.IsAlive(active_target)
		or Entity.IsDormant(active_target) then
		destroy_target_particle()
		return
	end
	local color = ui.target_ind_color:Get()
	local target_pos = Entity.GetAbsOrigin(active_target)
	update_line_particle(me, target_pos, color)
	update_mark_particle(active_target, color)
end

local function read_panel_bounds(panel)
	if not panel then return nil end
	local bounds = panel:GetBounds()
	if bounds and bounds.w and bounds.h and bounds.w > 8 and bounds.h > 8 then
		return { x = bounds.x, y = bounds.y, w = bounds.w, h = bounds.h }
	end
	return nil
end

local function panel_rect(panel_name, child_names)
	local panel = Panorama.GetPanelByName(panel_name, false)
	if not panel then return nil end
	if child_names then
		for i = 1, #child_names do
			local child = panel:FindChildTraverse(child_names[i])
			local rect = read_panel_bounds(child)
			if rect then return rect end
		end
	end
	return read_panel_bounds(panel)
end

local function is_hero_selected(me)
	if not me then return false end
	local player = Players.GetLocal()
	if not player then return false end
	local selected = Player.GetSelectedUnits(player)
	if not selected or #selected == 0 then return false end
	return selected[1] == me
end

local function refresh_hud_bounds(screen, ab_count)
	if hud_cache.ready
		and hud_cache.w == screen.x
		and hud_cache.h == screen.y
		and hud_cache.ab_count == ab_count then
		return
	end
	local now = GameRules.GetGameTime()
	if (now - hud_cache.at) < 0.25 and hud_cache.w == screen.x and hud_cache.h == screen.y and hud_cache.ab_count == ab_count then
		return
	end
	hud_cache.at = now
	hud_cache.w = screen.x
	hud_cache.h = screen.y
	hud_cache.ab_count = ab_count
	hud_cache.abilities = {}
	hud_cache.items = {}

	local found_item = false
	for i = 0, 5 do
		local rect = panel_rect("inventory_slot_" .. i, { "ItemImage" })
		hud_cache.items[i] = rect
		if rect then found_item = true end
	end
	hud_cache.neutral = panel_rect("inventory_neutral_slot", { "ItemImage" })

	local found_ab = false
	local top_row_y = hud_cache.items[0] and hud_cache.items[0].y or nil
	for i = 0, 6 do
		local rect = panel_rect("Ability" .. i, { "AbilityImage", "AbilityButton" })
		if rect and top_row_y and rect.y < top_row_y - 20 then
			rect.y = top_row_y
			rect.h = rect.w
		end
		hud_cache.abilities[i] = rect
		if rect then found_ab = true end
	end
	hud_cache.ready = found_item and found_ab
end

local function cached_text_size(font_sz, txt)
	local key = font_sz .. ":" .. txt
	local ts = text_size_cache[key]
	if not ts then
		ts = Render.TextSize(indicator_font, font_sz, txt)
		text_size_cache[key] = ts
	end
	return ts
end

local function normalize_item_key(name)
	if not name then return nil end
	if name:find("^item_dagon_") then return "item_dagon" end
	if name == "item_overwhelming_blink" or name == "item_swift_blink" or name == "item_arcane_blink" then
		return "item_blink"
	end
	return name
end

local function point_in_rect(px, py, rect)
	return px >= rect.x and py >= rect.y and px <= (rect.x + rect.w) and py <= (rect.y + rect.h)
end

local function draw_pill(right_x, top_y, enabled, on_txt, off_txt, font_sz, scale, theme)
	local txt = enabled and on_txt or off_txt
	local ts = cached_text_size(font_sz, txt)
	local pad_x = math.max(4, math.floor(4.5 * scale + 0.5))
	local pad_y = math.max(1, math.floor(1.5 * scale + 0.5))
	local w = math.floor(ts.x + pad_x * 2 + 0.5)
	local h = math.floor(ts.y + pad_y * 2 + 0.5)
	local x = math.floor(right_x - w + 0.5)
	local y = math.floor(top_y + 0.5)
	local r = math.max(3, math.floor(3.5 * scale + 0.5))

	local bg
	local border
	local tc
	if enabled then
		local p = theme.primary
		local b = theme.bg
		bg = Color(
			math.floor(b.r * 0.84 + p.r * 0.16 + 0.5),
			math.floor(b.g * 0.84 + p.g * 0.16 + 0.5),
			math.floor(b.b * 0.84 + p.b * 0.16 + 0.5),
			230
		)
		border = Color(p.r, p.g, p.b, 165)
		tc = Color(p.r, p.g, p.b, 255)
	else
		local b = theme.bg
		bg = Color(b.r, b.g, b.b, 215)
		border = Color(210, 76, 76, 125)
		tc = Color(224, 88, 88, 240)
	end

	Render.FilledRect(Vec2(x, y + 1), Vec2(x + w, y + h + 1), Color(0, 0, 0, 95), r)
	Render.FilledRect(Vec2(x, y), Vec2(x + w, y + h), bg, r)
	Render.Rect(Vec2(x, y), Vec2(x + w, y + h), border, r, Enum.DrawFlags.None, 1)

	local tx = x + (w - ts.x) * 0.5
	local ty = y + (h - ts.y) * 0.5
	Render.Text(indicator_font, font_sz, txt, Vec2(tx, ty + 1), Color(0, 0, 0, 140))
	Render.Text(indicator_font, font_sz, txt, Vec2(tx, ty), tc)

	return { x = x, y = y, w = w, h = h }
end

local function handle_indicator_key(data)
	if data.event == Enum.EKeyEvent.EKeyEvent_KEY_UP and state.swallow_key == data.key then
		state.swallow_key = nil
		return false
	end
	if data.event ~= Enum.EKeyEvent.EKeyEvent_KEY_DOWN then return true end
	if not is_bex_hero(state.hero) or not ui.enabled:Get() or not is_hero_selected(state.hero) or Input.IsInputCaptured() then return true end

	local lmb = data.key == Enum.ButtonCode.KEY_MOUSE1 and ui.ind_lmb_toggle:Get()
	local mmb = data.key == Enum.ButtonCode.KEY_MOUSE3 and ui.ind_mmb_toggle:Get()
	if not lmb and not mmb then return true end

	local cx, cy = Input.GetCursorPos()
	local hits = ui._indicator_hits
	for i = 1, #hits do
		local hit = hits[i]
		local matched = (lmb and point_in_rect(cx, cy, hit.pill))
			or (mmb and (point_in_rect(cx, cy, hit.pill) or point_in_rect(cx, cy, hit.icon)))
		if matched then
			hit.widget:Set(hit.key, not hit.widget:Get(hit.key))
			state.swallow_key = data.key
			return false
		end
	end
	return true
end

local function draw_indicators(me)
	ui._indicator_hits = {}
	update_target_particle(me, state.target)
	if not ui.enabled:Get() or not me or not Entity.IsAlive(me) then return end
	if not is_hero_selected(me) then return end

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
	refresh_hud_bounds(screen, #visible_abs)

	local s = screen.y / 1080
	local cx = screen.x * 0.5
	local on_txt = L("bex_ind_on")
	local off_txt = L("bex_ind_off")
	local font_sz = math.max(9, math.floor(10 * s + 0.5))
	local theme = {
		primary = Menu.Style("primary") or Color(216, 152, 152, 255),
		bg = Menu.Style("popup_background") or Menu.Style("main_background") or Color(16, 16, 20, 235),
	}

	if show_ab then
		local count = #visible_abs
		if count > 0 then
			local slot_w = (count >= 6 and 50 or (count == 5 and 56 or 60)) * s
			local gap = 5 * s
			local total_w = count * slot_w + (count - 1) * gap
			local start_x = cx - total_w * 0.5 - 14 * s
			local icon_y = screen.y - 134 * s

			for i = 1, count do
				local entry = visible_abs[i]
				local name = entry.name
				if ui._spell_ids[name] then
					local rect = hud_cache.abilities[entry.idx]
					if not rect then
						rect = { x = start_x + (i - 1) * (slot_w + gap), y = icon_y, w = slot_w, h = slot_w }
					end
					local pill = draw_pill(rect.x + rect.w - 2 * s, rect.y + 2 * s, spell_on(name), on_txt, off_txt, font_sz, s, theme)
					ui._indicator_hits[#ui._indicator_hits + 1] = {
						widget = ui.abilities,
						key = name,
						pill = pill,
						icon = rect,
					}
				end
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
				local key = normalize_item_key(Ability.GetName(item))
				local widget = key and ui._item_owner[key] or nil
				if widget then
					local rect = hud_cache.items[slot]
					if not rect then
						rect = {
							x = inv_x + (slot % 3) * (col_w + col_gap),
							y = inv_y + math.floor(slot / 3) * (row_h + row_gap),
							w = col_w,
							h = row_h,
						}
					end
					local pill = draw_pill(rect.x + rect.w - 2 * s, rect.y + 2 * s, item_on(key), on_txt, off_txt, font_sz, s, theme)
					ui._indicator_hits[#ui._indicator_hits + 1] = {
						widget = widget,
						key = key,
						pill = pill,
						icon = rect,
					}
				end
			end
		end

		local neutral = NPC.GetItemByIndex(me, 16)
		if neutral then
			local key = normalize_item_key(Ability.GetName(neutral))
			local widget = key and ui._item_owner[key] or nil
			if widget then
				local rect = hud_cache.neutral or {
					x = cx + 384 * s,
					y = screen.y - 116 * s,
					w = 42 * s,
					h = 42 * s,
				}
				local pill = draw_pill(rect.x + rect.w - 2 * s, rect.y + 2 * s, item_on(key), on_txt, off_txt, font_sz, s, theme)
				ui._indicator_hits[#ui._indicator_hits + 1] = {
					widget = widget,
					key = key,
					pill = pill,
					icon = rect,
				}
			end
		end
	end
end

local S = Enum.ModifierState
local U = Enum.UnitOrder
local I = Enum.PlayerOrderIssuer

local IMMOBILE_STATES = {
	S.MODIFIER_STATE_STUNNED,
	S.MODIFIER_STATE_ROOTED,
	S.MODIFIER_STATE_FROZEN,
}

local HARD_DISABLE_STATES = {
	S.MODIFIER_STATE_STUNNED,
	S.MODIFIER_STATE_HEXED,
	S.MODIFIER_STATE_FROZEN,
}

local SAVE_MODIFIERS = {
	"modifier_item_glimmer_cape_fade",
	"modifier_ghost_state",
	"modifier_item_ethereal_blade_ethereal",
	"modifier_eul_cyclone",
	"modifier_wind_waker",
	"modifier_item_aeon_disk_buff",
	"modifier_necrolyte_sadist_active",
	"modifier_pugna_decrepify",
	"modifier_windrunner_windrun",
	"modifier_ember_spirit_flame_guard",
	"modifier_item_solar_crest_armor_addition",
	"modifier_item_pavise_shield",
}

local REFLECT_MODIFIERS = {
	"modifier_item_lotus_orb_active",
	"modifier_antimage_counterspell",
	"modifier_item_mirror_shield",
}

local DAMAGE_RETURN_MODIFIERS = {
	"modifier_item_blade_mail_reflect",
	"modifier_nyx_assassin_spiked_carapace",
}

local ETHEREAL_MODIFIERS = {
	"modifier_ghost_state",
	"modifier_item_ethereal_blade_ethereal",
	"modifier_necrolyte_sadist_active",
	"modifier_pugna_decrepify",
	"modifier_muerta_pierce_the_veil_buff",
	"modifier_item_book_of_shadows_buff",
}

local function is_ethereal(unit)
	return unit ~= nil and NPC.HasAnyModifier(unit, ETHEREAL_MODIFIERS)
end

local BARRIER_MODIFIERS = {
	"modifier_item_pipe_barrier",
	"modifier_item_crimson_guard_extra",
	"modifier_item_pavise_shield",
	"modifier_item_solar_crest_armor_addition",
	"modifier_abaddon_aphotic_shield",
	"modifier_item_eternal_shroud_barrier",
	"modifier_item_glimmer_cape_barrier",
}

local BREAKER_SPEC = {
	item_diffusal_blade = { pierce = false, mode = "target" },
	item_disperser = { pierce = false, mode = "target" },
	item_hurricane_pike = { pierce = false, mode = "target" },
	item_force_staff = { pierce = false, mode = "target" },
	item_caduceus = { pierce = false, mode = "target" },
	item_rod_of_atos = { pierce = false, mode = "target" },
	item_dagon = { pierce = false, mode = "target" },
	item_ethereal_blade = { pierce = false, mode = "target" },
	item_harpoon = { pierce = false, mode = "target" },
	item_heavens_halberd = { pierce = false, mode = "target" },
	item_cyclone = { pierce = false, mode = "target" },
	item_wind_waker = { pierce = false, mode = "target" },
	item_orchid = { pierce = false, mode = "target" },
	item_nullifier = { pierce = true, mode = "target" },
	item_sheepstick = { pierce = false, mode = "target" },
	item_bloodthorn = { pierce = false, mode = "target" },
	item_abyssal_blade = { pierce = true, mode = "target" },
}

local INVIS_MODS = {
	"modifier_item_silver_edge_windwalk",
	"modifier_item_invisibility_edge_windwalk",
	"modifier_bounty_hunter_wind_walk",
}

local function clamp(v, lo, hi)
	if v < lo then return lo end
	if v > hi then return hi end
	return v
end

local function latency()
	return clamp(NetChannel.GetLatency(Enum.Flow.FLOW_OUTGOING) or 0, 0, 0.35)
end

local function is_immune(unit)
	return NPC.HasState(unit, S.MODIFIER_STATE_INVULNERABLE)
		or NPC.HasState(unit, S.MODIFIER_STATE_MAGIC_IMMUNE)
		or NPC.HasState(unit, S.MODIFIER_STATE_DEBUFF_IMMUNE)
end

local function is_hard_disabled(unit)
	return NPC.HasState(unit, S.MODIFIER_STATE_STUNNED)
		or NPC.HasState(unit, S.MODIFIER_STATE_HEXED)
		or NPC.HasState(unit, S.MODIFIER_STATE_FROZEN)
end

local function is_immobilized(unit)
	return is_hard_disabled(unit)
		or NPC.HasState(unit, S.MODIFIER_STATE_ROOTED)
		or NPC.HasState(unit, S.MODIFIER_STATE_NIGHTMARED)
end

local function state_remaining(unit, states)
	local rem = 0
	for _, dur in pairs(NPC.GetStatesDuration(unit, states, true)) do
		if dur > rem then rem = dur end
	end
	return rem
end

local BLINK_ITEMS = {
	"item_overwhelming_blink",
	"item_swift_blink",
	"item_arcane_blink",
	"item_blink",
}

local function get_item(me, name)
	if name == "item_dagon" then
		for lvl = 5, 2, -1 do
			local d = NPC.GetItem(me, "item_dagon_" .. lvl, true)
			if d then return d end
		end
		return NPC.GetItem(me, "item_dagon", true)
	end
	if name == "item_blink" then
		for i = 1, #BLINK_ITEMS do
			local b = NPC.GetItem(me, BLINK_ITEMS[i], true)
			if b then return b end
		end
		return nil
	end
	return NPC.GetItem(me, name, true)
end

local function has_modifier_fragment(unit, fragment)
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

local function is_in_forced_motion(me, now)
	return now < combat.push_until
		or NPC.HasModifier(me, "modifier_item_forcestaff_active")
		or NPC.HasModifier(me, "modifier_item_hurricane_pike_active")
end

local function is_casting_phase(me)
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

local function can_ability(me, ab)
	if not ab or Ability.IsHidden(ab) or Ability.GetLevel(ab) <= 0 then return false end
	local name = Ability.GetName(ab)
	if name and GameRules.GetGameTime() < (combat.item_cd[name] or 0) then
		return false
	end
	return Ability.IsCastable(ab, NPC.GetMana(me))
end

local function can_item(me, item)
	if not item then return false end
	local name = Ability.GetName(item)
	if name and GameRules.GetGameTime() < (combat.item_cd[name] or 0) then
		return false
	end
	return Ability.IsCastable(item, NPC.GetMana(me))
end

local function cast_range(me, ab, fallback)
	local base = Ability.GetCastRange(ab) or 0
	if base <= 0 then base = fallback or 0 end
	return base + (NPC.GetCastRangeBonus(me) or 0)
end

local function special(ab, key, fallback)
	if not ab then return fallback end
	local val = Ability.GetLevelSpecialValueFor(ab, key)
	if val and val > 0 then return val end
	return fallback
end

local function delay_order(now, ab, min_delay)
	combat.await_attack_until = 0
	local cp = ab and Ability.GetCastPoint(ab, true) or 0
	local lat = latency()
	if ab then
		local name = Ability.GetName(ab)
		if name then
			combat.item_cd[name] = now + math.max(0.22, cp + 0.18) + lat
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

local function enemies_in_radius(me, pos, radius, ignore_ill)
	return Heroes.InRadius(pos, radius, Entity.GetTeamNum(me), Enum.TeamType.TEAM_ENEMY, ignore_ill, true) or {}
end

local function allies_in_radius(me, pos, radius, ignore_ill)
	return Heroes.InRadius(pos, radius, Entity.GetTeamNum(me), Enum.TeamType.TEAM_FRIEND, ignore_ill, true) or {}
end

local function update_motion(me, now)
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
							local jump = dist_xy(prev.x, prev.y, x, y)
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

local function predict_pos(target, seconds)
	local tx, ty, tz = Entity.GetAbsOriginXYZ(target)
	if not tx then return nil end
	local immobile = state_remaining(target, IMMOBILE_STATES)
	local horizon = clamp(seconds - immobile, 0, 1.35)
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
	if vx == 0 and vy == 0 and NPC.IsRunning(target) and not is_immobilized(target) then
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

local function clamp_to_range(from_pos, to_pos, min_r, max_r)
	local dx, dy = to_pos.x - from_pos.x, to_pos.y - from_pos.y
	local d = math.sqrt(dx * dx + dy * dy)
	if d < 1 then
		return Vector(from_pos.x + min_r, from_pos.y, from_pos.z)
	end
	local clamped = clamp(d, min_r, max_r)
	if math.abs(clamped - d) < 1 then return to_pos end
	return Vector(from_pos.x + (dx / d) * clamped, from_pos.y + (dy / d) * clamped, to_pos.z)
end

local function blocked_by_invis(me)
	for i = 1, #INVIS_MODS do
		local mod = INVIS_MODS[i]
		if ui.attack_invis:Get(mod) and NPC.HasModifier(me, mod) then
			return true
		end
	end
	if ui.attack_invis:Get("all_invis") and NPC.HasState(me, S.MODIFIER_STATE_INVISIBLE) then
		return true
	end
	return false
end

local function needs_linken_break(target)
	if NPC.IsLinkensProtected(target) then return true end
	if ui.break_lotus:Get() and NPC.IsMirrorProtected(target) then return true end
	return false
end

local function try_linken_break(me, target, now)
	if NPC.HasState(me, S.MODIFIER_STATE_MUTED) or not needs_linken_break(target) then
		return false
	end
	local immune = is_immune(target)
	local dist = dist_entities(me, target)
	local order = ui.linken:ListEnabled()
	for i = 1, #order do
		local name = order[i]
		local spec = BREAKER_SPEC[name]
		if spec and (not immune or spec.pierce) then
			local item = get_item(me, name)
			if can_item(me, item) and dist <= cast_range(me, item, 600) + 35 then
				if spec.mode == "position" then
					local pos = predict_pos(target, 0.15 + latency())
					if pos then
						Ability.CastPosition(item, pos)
						delay_order(now, item, 0.12)
						log("linken break: " .. name)
						return true
					end
				else
					Ability.CastTarget(item, target)
					delay_order(now, item, 0.12)
					log("linken break: " .. name)
					return true
				end
			end
		end
	end
	return false
end

local function try_team_and_hp_items(me, target, now)
	if NPC.HasState(me, S.MODIFIER_STATE_MUTED) then return false end
	local my_pos = Entity.GetAbsOrigin(me)
	local allies = #allies_in_radius(me, my_pos, 1100, true)
	local hp = hp_percent(me)
	local mp = NPC.GetMaxMana(me) > 0 and (NPC.GetMana(me) / NPC.GetMaxMana(me)) * 100 or 100

	local function cast_nt(name)
		if not item_on(name) then return false end
		local item = get_item(me, name)
		if not can_item(me, item) then return false end
		Ability.CastNoTarget(item)
		delay_order(now, item, 0.08)
		log("item: " .. name)
		return true
	end

	if item_on("item_manta") and (NPC.IsSilenced(me) or NPC.HasState(me, S.MODIFIER_STATE_ROOTED)) then
		local manta = get_item(me, "item_manta")
		if can_item(me, manta) then
			Ability.CastNoTarget(manta)
			delay_order(now, manta, 0.08)
			log("item: item_manta")
			return true
		end
	end

	if item_on("item_disperser") and (NPC.IsSilenced(me) or NPC.HasState(me, S.MODIFIER_STATE_ROOTED)) then
		local disp = get_item(me, "item_disperser")
		if can_item(me, disp) then
			Ability.CastTarget(disp, me)
			delay_order(now, disp, 0.08)
			log("item: item_disperser")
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
	if #enemies_in_radius(me, my_pos, 650, true) >= ui.team_shivas:Get() then
		if cast_nt("item_shivas_guard") then return true end
	end

	local ally_list = allies_in_radius(me, my_pos, 1000, true)
	local function find_low_ally(max_r, hp_limit)
		if hp_limit <= 0 then return nil end
		local best, best_hp
		for i = 1, #ally_list do
			local a = ally_list[i]
			if Entity.IsAlive(a) and dist_entities(me, a) <= max_r then
				local ahp = hp_percent(a)
				if ahp <= hp_limit and (not best_hp or ahp < best_hp) then
					best, best_hp = a, ahp
				end
			end
		end
		return best
	end

	local function cast_ally_item(name, ally)
		if not ally or not item_on(name) then return false end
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
		local item = get_item(me, name)
		if not can_item(me, item) then return false end
		Ability.CastTarget(item, ally)
		delay_order(now, item, 0.08)
		combat.item_cd[name] = now + 0.6 + latency()
		log("team save: " .. name)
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
			if Entity.IsAlive(a) and dist_entities(me, a) <= 900
				and (NPC.IsSilenced(a) or NPC.HasState(a, S.MODIFIER_STATE_ROOTED) or hp_percent(a) <= 50) then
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
		local locket = get_item(me, "item_holy_locket")
		if can_item(me, locket) and (Ability.GetCurrentCharges(locket) or 0) >= 5 then
			local l_ally = find_low_ally(500, locket_hp)
			if l_ally and cast_ally_item("item_holy_locket", l_ally) then return true end
		end
		if hp <= locket_hp then
			for _, wname in ipairs({ "item_magic_wand", "item_magic_stick" }) do
				local wand = get_item(me, wname)
				if can_item(me, wand) and (Ability.GetCurrentCharges(wand) or 0) >= 5 then
					Ability.CastNoTarget(wand)
					delay_order(now, wand, 0.08)
					log("team heal: " .. wname)
					return true
				end
			end
		end
	end

	if hp <= ui.satanic_hp:Get() and cast_nt("item_satanic") then return true end
	if hp <= ui.bloodstone_hp:Get() and target and dist_entities(me, target) <= 600 and cast_nt("item_bloodstone") then return true end
	if hp >= ui.soul_ring_hp:Get() and mp <= 85 and cast_nt("item_soul_ring") then return true end

	if target and dist_entities(me, target) <= 900 then
		if cast_nt("item_crellas_crozier") then return true end
	end

	if target and dist_entities(me, target) <= 850 then
		if cast_nt("item_black_king_bar") then return true end
		if cast_nt("item_minotaur_horn") then return true end
		if cast_nt("item_blade_mail") then return true end
		if cast_nt("item_phase_boots") then return true end
		if cast_nt("item_armlet") then return true end
		if item_on("item_mask_of_madness") then
			local ready_spell = false
			for _, ab_name in ipairs({ "bex_cosmic_horrors", "bex_shriek", "bex_eldritch_grasp", "bex_tendril", "bex_howling_mass", "bex_engorge" }) do
				if can_ability(me, NPC.GetAbility(me, ab_name)) then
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

	if ui.refresher_enable:Get() and item_on("item_refresher") and target
		and mp >= ui.refresher_min_mana:Get()
		and hp <= ui.refresher_hp:Get() then
		local near_en = #enemies_in_radius(me, my_pos, 900, true)
		if near_en >= ui.refresher_enemies:Get() and (hp_percent(target) >= 25 or near_en >= 2) then
			local req_spells = ui.refresher_spells:ListEnabled()
			local tracked = 0
			local all_on_cd = true
			for i = 1, #req_spells do
				local sname = req_spells[i]
				if spell_on(sname) then
					local ab = NPC.GetAbility(me, sname)
					if ab and Ability.GetLevel(ab) > 0 then
						tracked = tracked + 1
						if Ability.IsReady(ab) then
							all_on_cd = false
							break
						end
					end
				end
			end
			if tracked > 0 and all_on_cd then
				if cast_nt("item_refresher") then return true end
			end
		end
	end

	return false
end

local function try_blink(me, target, now)
	if NPC.HasState(me, S.MODIFIER_STATE_MUTED) or not item_on("item_blink") then return false end
	local blink = get_item(me, "item_blink")
	if not can_item(me, blink) then return false end
	local dist = dist_entities(me, target)
	local atk_range = NPC.GetAttackRange(me) + NPC.GetAttackRangeBonus(me)
	local offset_pct = ui.distance_from_target:Get()
	local desired_dist = clamp(atk_range * (1 + offset_pct / 100), 120, atk_range + 250)
	local blink_range = special(blink, "blink_range", 1200) - 20
	if dist <= math.max(desired_dist + 180, 520) or dist > blink_range + desired_dist then
		return false
	end
	local my_pos = Entity.GetAbsOrigin(me)
	local target_pos = predict_pos(target, 0.1 + latency()) or Entity.GetAbsOrigin(target)
	local dx, dy = my_pos.x - target_pos.x, my_pos.y - target_pos.y
	local len = math.sqrt(dx * dx + dy * dy)
	if len < 1 then return false end
	local land = Vector(target_pos.x + (dx / len) * desired_dist, target_pos.y + (dy / len) * desired_dist, target_pos.z)
	land = clamp_to_range(my_pos, land, 150, blink_range)
	Ability.CastPosition(blink, land)
	delay_order(now, blink, 0.12)
	log("blink")
	return true
end

local function try_offensive_items(me, target, now)
	if NPC.HasState(me, S.MODIFIER_STATE_MUTED) then return false end
	local reflect_up = NPC.HasAnyModifier(target, REFLECT_MODIFIERS)
	local linken_up = needs_linken_break(target)
	if linken_up then
		if try_linken_break(me, target, now) then return true end
	end

	local dist = dist_entities(me, target)
	local immune = is_immune(target)
	local disable_rem = state_remaining(target, HARD_DISABLE_STATES)
	local immobile_rem = state_remaining(target, IMMOBILE_STATES)
	local can_cc = disable_rem <= 0.3

	local function cast_tgt(name, extra)
		if not item_on(name) then return false end
		local item = get_item(me, name)
		if not can_item(me, item) or dist > cast_range(me, item, 600) + (extra or 30) then return false end
		Ability.CastTarget(item, target)
		delay_order(now, item, 0.08)
		log("item: " .. name)
		return true
	end

	local function cast_pos(name, travel_speed, extra)
		if not item_on(name) then return false end
		local item = get_item(me, name)
		if not can_item(me, item) or dist > cast_range(me, item, 700) + (extra or 30) then return false end
		local delay = latency() + (travel_speed and (dist / travel_speed) or 0.2)
		local pos = predict_pos(target, delay)
		if not pos then return false end
		Ability.CastPosition(item, pos)
		delay_order(now, item, 0.09)
		log("item: " .. name)
		return true
	end

	if item_on("item_nullifier") then
		if not ui.smart_nullifier:Get() or NPC.HasAnyModifier(target, SAVE_MODIFIERS) then
			if cast_tgt("item_nullifier") then return true end
		end
	end

	if item_on("item_brick") then
		local mode = ui.brick_mode:Get()
		local has_barrier = NPC.HasAnyModifier(target, BARRIER_MODIFIERS)
		if mode == 0 or has_barrier or (mode == 1 and hp_percent(target) <= 45) then
			if cast_tgt("item_brick") then return true end
		end
	end

	if not immune then
		local can_target = not linken_up and not reflect_up
		if can_target and can_cc and cast_tgt("item_sheepstick") then return true end

		local target_stunned = NPC.HasState(target, S.MODIFIER_STATE_STUNNED)
		if can_target and not NPC.HasState(target, S.MODIFIER_STATE_SILENCED) then
			if (not target_stunned or ui.use_in_stun:Get("item_bloodthorn")) and cast_tgt("item_bloodthorn") then
				return true
			end
			if (not target_stunned or ui.use_in_stun:Get("item_orchid")) and cast_tgt("item_orchid") then
				return true
			end
		end

		if immobile_rem <= 0.35 then
			if cast_pos("item_gungir", 1600) then
				combat.root_cast_until = now + dist / 1600 + 0.35 + latency()
				return true
			end
			if can_target and cast_tgt("item_rod_of_atos") then
				combat.root_cast_until = now + dist / 1600 + 0.35 + latency()
				return true
			end
		end

		if can_target and cast_tgt("item_disperser") then return true end
		if can_target and cast_tgt("item_diffusal_blade") then return true end
		if not NPC.HasModifier(target, "modifier_item_veil_of_discord_debuff") and cast_pos("item_veil_of_discord", 1800) then return true end
		if can_target and cast_tgt("item_ethereal_blade") then return true end
		if can_target and cast_tgt("item_skypiercer") then return true end
		if can_target and cast_tgt("item_dagon") then return true end
		if not NPC.HasModifier(target, "modifier_item_blood_grenade_debuff") and cast_pos("item_blood_grenade", 1200) then return true end
		if can_target and cast_tgt("item_bloodslinger") then return true end
		if can_target and not NPC.HasModifier(target, "modifier_item_spirit_vessel_damage") and cast_tgt("item_spirit_vessel") then return true end
		if can_target and not NPC.HasModifier(target, "modifier_item_urn_damage") and cast_tgt("item_urn_of_shadows") then return true end
		if can_target and cast_tgt("item_solar_crest") then return true end
		if can_target and cast_tgt("item_essence_distiller") then return true end
		if can_target and cast_tgt("item_jidi_pollen_bag") then return true end
		if can_target and cast_tgt("item_crippling_crossbow") then return true end
		if cast_tgt("item_heavy_blade") then return true end
		if cast_tgt("item_riftshadow_prism") then return true end
		if can_target and cast_tgt("item_polliwog_charm") then return true end
		if can_target and dist >= 300 and cast_tgt("item_harpoon") then return true end
		if can_target and can_cc and NPC.IsAttacking(target) and not NPC.HasState(target, S.MODIFIER_STATE_DISARMED) then
			if cast_tgt("item_heavens_halberd") then return true end
		end
		if cast_pos("item_fallen_sky", 1400) then return true end

		local cc_rem = math.max(immobile_rem, disable_rem)
		local engorging_now = now < combat.engorge_cast_until or combat.engorge_cached or has_modifier_fragment(me, "engorge")
		if not engorging_now and not is_in_forced_motion(me, now) then
			local target_pos = Entity.GetAbsOrigin(target)
			local base_ms = NPC.GetBaseSpeed(target) or 300
			local ms = NPC.GetMoveSpeed(target) or 300
			local slowed = ms <= 280 or (base_ms > 0 and ms <= base_ms * 0.92)
			local root_flying = now < combat.root_cast_until
			local clump_ok = target_pos ~= nil and #enemies_in_radius(me, target_pos, 400, true) >= 2
			local cc_ok = cc_rem > 0 or root_flying
			local safe_hp = hp_percent(me) > 25 or (hp_percent(target) <= 40 and cc_rem > 0)
			if safe_hp and (cc_ok or slowed or clump_ok) and target_pos then
				for _, mname in ipairs({ "item_starforge", "item_meteor_hammer" }) do
					if item_on(mname) then
						local mitem = get_item(me, mname)
						if can_item(me, mitem) and dist <= cast_range(me, mitem, 600) + 30 then
							local my_pos = Entity.GetAbsOrigin(me)
							local aim = target_pos
							if cc_rem < 1.35 and not root_flying then
								local lead = clamp(2.5 - cc_rem, 0.2, 1.4) * 0.55 + latency()
								aim = predict_pos(target, lead) or target_pos
							end
							if my_pos then
								aim = clamp_to_range(my_pos, aim, 0, cast_range(me, mitem, 600))
							end
							Ability.CastPosition(mitem, aim)
							combat.meteor_guard_until = now + 0.55 + latency()
							delay_order(now, mitem, 0.45)
							log("item: " .. mname)
							return true
						end
					end
				end
			end
		end

		for _, push_name in ipairs({ "item_hurricane_pike", "item_force_staff", "item_caduceus" }) do
			if item_on(push_name) then
				local push_item = get_item(me, push_name)
				if can_item(me, push_item) then
					local mode = ui.hurricane_mode:Get()
					if mode == 0 then
						if can_target and dist <= cast_range(me, push_item, 550) + 20 and cast_tgt(push_name) then
							combat.target_push_until = now + 0.55
							return true
						end
					elseif mode == 1 and dist >= 420 and not is_in_forced_motion(me, now) then
						local my_pos = Entity.GetAbsOrigin(me)
						local t_pos = Entity.GetAbsOrigin(target)
						local fwd = Entity.GetRotation(me):GetForward()
						if my_pos and t_pos and fwd then
							local dx, dy = t_pos.x - my_pos.x, t_pos.y - my_pos.y
							local len = math.sqrt(dx * dx + dy * dy)
							if len > 1 and (fwd.x * (dx / len) + fwd.y * (dy / len)) >= 0.78 then
								Ability.CastTarget(push_item, me)
								combat.push_until = now + 0.55
								delay_order(now, push_item, 0.06)
								log("item: " .. push_name .. " (chase)")
								return true
							end
						end
					end
				end
			end
		end
	end

	if can_cc and cast_tgt("item_abyssal_blade", 80) then return true end

	if item_on("item_manta") and NPC.IsSilenced(me) then
		local manta = get_item(me, "item_manta")
		if can_item(me, manta) then
			Ability.CastNoTarget(manta)
			delay_order(now, manta, 0.08)
			return true
		end
	end

	if item_on("item_mjollnir") and not NPC.HasModifier(me, "modifier_item_mjollnir_static") then
		local mj = get_item(me, "item_mjollnir")
		if can_item(me, mj) then
			Ability.CastTarget(mj, me)
			delay_order(now, mj, 0.08)
			return true
		end
	end

	local engorging_now = now < combat.engorge_cast_until or combat.engorge_cached or has_modifier_fragment(me, "engorge")
	if not engorging_now and not is_in_forced_motion(me, now) then
		local cyclone_mod = NPC.GetModifier(target, "modifier_eul_cyclone") or NPC.GetModifier(target, "modifier_wind_waker")
		local cyclone_rem = cyclone_mod and ((Modifier.GetDieTime(cyclone_mod) or 0) - now) or 0
		if cyclone_rem >= 1.9 and cyclone_rem <= 2.7 then
			local target_pos = Entity.GetAbsOrigin(target)
			if target_pos then
				for _, mname in ipairs({ "item_starforge", "item_meteor_hammer" }) do
					if item_on(mname) then
						local mitem = get_item(me, mname)
						if can_item(me, mitem) and dist <= cast_range(me, mitem, 600) + 30 then
							local my_pos = Entity.GetAbsOrigin(me)
							local aim = my_pos and clamp_to_range(my_pos, target_pos, 0, cast_range(me, mitem, 600)) or target_pos
							Ability.CastPosition(mitem, aim)
							combat.meteor_guard_until = now + 0.55 + latency()
							delay_order(now, mitem, 0.45)
							log("item: " .. mname .. " (cyclone)")
							return true
						end
					end
				end
			end
		end
	end

	return false
end

local function pick_grasp_unit(me, target, grasp, mode_override)
	local mode = mode_override or ui.grasp_target:Get()
	local my_range = cast_range(me, grasp, 700)
	local tentacle_range = special(grasp, "tentacle_range", 425)
	local first_delay = special(grasp, "latch_first_tick_delay", 0.25)
	local hit_range = math.max(150, tentacle_range - 35)
	local target_pos = Entity.GetAbsOrigin(target)
	local pred_pos = predict_pos(target, first_delay + latency()) or target_pos

	local function valid_anchor(unit)
		if not unit or not Entity.IsAlive(unit) or not Entity.IsSameTeam(me, unit) then return false end
		if dist_entities(me, unit) > my_range then return false end
		local ux, uy = Entity.GetAbsOriginXYZ(unit)
		if not ux then return false end
		if dist_xy(ux, uy, target_pos.x, target_pos.y) > hit_range then return false end
		if dist_xy(ux, uy, pred_pos.x, pred_pos.y) > tentacle_range then return false end
		return true
	end

	if mode == 1 then
		return valid_anchor(me) and me or nil
	end

	local units = NPCs.InRadius(Entity.GetAbsOrigin(me), my_range, Entity.GetTeamNum(me), Enum.TeamType.TEAM_FRIEND, false, true)
	local best, best_score
	for i = 1, #units do
		local u = units[i]
		local hero_ok = mode ~= 2 or (Entity.IsHero(u) and u ~= me)
		if hero_ok and valid_anchor(u) then
			local score
			if mode == 3 then
				score = dist_entities(u, target)
			else
				score = dist_entities(me, u)
			end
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

local function is_in_howling_mass(me)
	local engorge = NPC.GetAbility(me, "bex_engorge")
	if engorge and not Ability.IsHidden(engorge) then
		return true
	end
	return has_modifier_fragment(me, "bex_howling_mass")
end

local function is_engorging(me, now)
	if now < combat.engorge_check_at then
		return combat.engorge_cached
	end
	combat.engorge_check_at = now + 0.06
	if has_modifier_fragment(me, "engorge") then
		combat.engorge_cached = true
		return true
	end
	local my_pos = Entity.GetAbsOrigin(me)
	if my_pos then
		local near = enemies_in_radius(me, my_pos, 450, true)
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

local function get_ally_fountain_pos(me)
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
	if team == Enum.TeamNum.TEAM_DIRE then
		combat.fountain_pos = Vector(7200, 6800, 384)
	else
		combat.fountain_pos = Vector(-7200, -6800, 384)
	end
	return combat.fountain_pos
end

local function find_pull_destination(me)
	local fountain = get_ally_fountain_pos(me)
	local allies = allies_in_radius(me, Entity.GetAbsOrigin(me), 2500, true)
	local best_ally, best_score
	for i = 1, #allies do
		local ally = allies[i]
		if ally ~= me and Entity.IsAlive(ally) then
			local d_self = dist_entities(me, ally)
			local ally_pos = Entity.GetAbsOrigin(ally)
			local d_base = dist_xy(ally_pos.x, ally_pos.y, fountain.x, fountain.y)
			local score = d_self + d_base * 0.25
			if not best_score or score < best_score then
				best_ally, best_score = ally_pos, score
			end
		end
	end
	return best_ally or fountain
end

local function has_madness_debuff(unit)
	if not unit then return false end
	local mods = NPC.GetModifiers(unit)
	if not mods then return false end
	for i = 1, #mods do
		local m = mods[i]
		local name = Modifier.GetName(m)
		if name and name:find("madness", 1, true) then
			local stacks = Modifier.GetStackCount(m) or 0
			if ui.debug:Get() then
				local seen_key = name .. ":" .. tostring(stacks >= 100)
				if not combat.madness_seen[seen_key] then
					combat.madness_seen[seen_key] = true
					log("madness mod: " .. name .. " stacks=" .. tostring(stacks))
				end
			end
			if name:find("debuff", 1, true)
				or name:find("active", 1, true)
				or name:find("triggered", 1, true)
				or name:find("victim", 1, true)
				or name:find("proc", 1, true)
				or name:find("loss", 1, true)
				or name:find("berserk", 1, true)
				or stacks >= 100 then
				return true
			end
		end
	end
	return false
end

local function find_shriek_target(me, primary_target, shriek_range)
	local function valid_enemy(u)
		return u and Entity.IsAlive(u) and not Entity.IsDormant(u)
			and NPC.IsVisible(u) and not is_immune(u) and dist_entities(me, u) <= shriek_range
	end

	if valid_enemy(primary_target) and not has_madness_debuff(primary_target) then
		return primary_target
	end

	local my_pos = Entity.GetAbsOrigin(me)
	local ref = valid_enemy(primary_target) and primary_target or me
	local enemies = enemies_in_radius(me, my_pos, shriek_range, true)
	local best, best_dist
	for i = 1, #enemies do
		local enemy = enemies[i]
		if enemy ~= primary_target and valid_enemy(enemy) and not has_madness_debuff(enemy) then
			local d = dist_entities(ref, enemy)
			if not best_dist or d < best_dist then
				best, best_dist = enemy, d
			end
		end
	end
	return best
end

local function cast_spell_by_id(me, target, now, id, in_ult, engorging, pull_dest)
	if not spell_on(id) then return false end
	local my_pos = Entity.GetAbsOrigin(me)
	local target_pos = Entity.GetAbsOrigin(target)
	local dist = dist_entities(me, target)
	local immune = is_immune(target)
	local tag = in_ult and "ult cast: " or "cast: "

	if id == "bex_engorge" then
		if engorging then return false end
		local engorge = NPC.GetAbility(me, "bex_engorge")
		if can_ability(me, engorge) then
			local r = special(engorge, "radius", 350)
			if #enemies_in_radius(me, my_pos, r, true) >= ui.engorge_enemies:Get() then
				Ability.CastNoTarget(engorge)
				local cp = Ability.GetCastPoint(engorge, true) or 0
				combat.engorge_cast_until = now + cp + latency() + 0.14
				combat.next_move = math.max(combat.next_move, combat.engorge_cast_until)
				delay_order(now, engorge, 0.15)
				log(tag .. id)
				return true
			end
		end
		return false
	end

	if id == "bex_howling_mass" then
		if in_ult then return false end
		local ult = NPC.GetAbility(me, "bex_howling_mass")
		if can_ability(me, ult) then
			local hp_ok = hp_percent(me) <= ui.ult_hp:Get()
			local enemies_ok = #enemies_in_radius(me, my_pos, 800, true) >= ui.ult_enemies:Get()
			if hp_ok or enemies_ok then
				Ability.CastNoTarget(ult)
				combat.next_move = 0
				delay_order(now, ult, 0.35)
				log(tag .. id)
				return true
			end
		end
		return false
	end

	if id == "bex_tendril" then
		local tendril = NPC.GetAbility(me, "bex_tendril")
		if can_ability(me, tendril) and not immune then
			local r = cast_range(me, tendril, 900)
			local anchor_pos = (in_ult and engorging) and (pull_dest or my_pos) or target_pos
			local count_pos = (in_ult and engorging) and my_pos or target_pos
			local min_en = in_ult and ui.ult_tendril_enemies:Get() or ui.tendril_enemies:Get()
			if dist_xy(my_pos.x, my_pos.y, anchor_pos.x, anchor_pos.y) <= r + 150
				and #enemies_in_radius(me, count_pos, 800, true) >= min_en then
				local target_pt = (in_ult and engorging) and anchor_pos or (predict_pos(target, 0.3 + latency()) or target_pos)
				local place = clamp_to_range(my_pos, target_pt, 150, r)
				Ability.CastPosition(tendril, place)
				delay_order(now, tendril, in_ult and 0.15 or 0.18)
				log(tag .. id)
				return true
			end
		end
		return false
	end

	if id == "bex_eldritch_grasp" then
		local grasp = NPC.GetAbility(me, "bex_eldritch_grasp")
		if can_ability(me, grasp) and not immune and not NPC.HasModifier(target, "modifier_bex_eldritch_grasp") then
			local mode = in_ult and ui.ult_grasp_target:Get() or ui.grasp_target:Get()
			local anchor = pick_grasp_unit(me, target, grasp, mode)
			if anchor then
				Ability.CastTarget(grasp, anchor)
				delay_order(now, grasp, 0.08)
				log(tag .. id)
				return true
			end
		end
		return false
	end

	if id == "bex_cosmic_horrors" then
		local cosmic = NPC.GetAbility(me, "bex_cosmic_horrors")
		if can_ability(me, cosmic) and not immune and now >= combat.target_push_until then
			local max_r = cast_range(me, cosmic, 900)
			local min_r = special(cosmic, "min_range", 200)
			if dist <= max_r + 120 then
				local cast_pos = target_pos
				local use_predict = in_ult and ui.ult_cosmic_predict:Get() or ui.cosmic_predict:Get()
				if in_ult and engorging then
					cast_pos = pull_dest or my_pos
				elseif use_predict then
					local travel = special(cosmic, "projectile_travel_time", 0.75)
					local cp = Ability.GetCastPoint(cosmic, true) or 0.3
					cast_pos = predict_pos(target, travel + cp + latency()) or target_pos
				end
				cast_pos = clamp_to_range(my_pos, cast_pos, min_r, max_r)
				Ability.CastPosition(cosmic, cast_pos)
				delay_order(now, cosmic, in_ult and 0.15 or 0.18)
				log(tag .. id)
				return true
			end
		end
		return false
	end

	if id == "bex_shriek" then
		local shriek = NPC.GetAbility(me, "bex_shriek")
		if now >= combat.next_shriek_cast and can_ability(me, shriek) and not immune
			and not Ability.IsChannelling(shriek) and not has_modifier_fragment(me, "shriek") then
			local beh = Ability.GetBehavior(shriek, false) or 0
			local is_no_target = (beh & Enum.AbilityBehavior.DOTA_ABILITY_BEHAVIOR_NO_TARGET) ~= 0
			if is_no_target or in_ult then
				local rad = special(shriek, "radial_blast_radius", 550)
				if dist <= rad + 80 or #enemies_in_radius(me, my_pos, rad + 80, true) > 0 then
					if is_no_target then
						Ability.CastNoTarget(shriek)
					else
						local aim = predict_pos(target, 0.3 + dist / 1500 + latency()) or target_pos
						Ability.CastPosition(shriek, aim)
					end
					combat.next_shriek_cast = now + 0.6
					combat.next_move = math.max(combat.next_move, now + (Ability.GetCastPoint(shriek, true) or 0.3) + latency() + 0.08)
					delay_order(now, shriek, 0.2)
					log(tag .. id .. " (no_target=" .. tostring(is_no_target) .. ")")
					return true
				end
			else
				if is_in_forced_motion(me, now) or now < combat.target_push_until then
					return false
				end
				local r = cast_range(me, shriek, 1100)
				local aim_target = find_shriek_target(me, target, r + 100)
				if aim_target then
					local aim_dist = dist_entities(me, aim_target)
					local aim_pos = Entity.GetAbsOrigin(aim_target)
					local aim = predict_pos(aim_target, 0.3 + aim_dist / 1500 + latency()) or aim_pos
					local cp = Ability.GetCastPoint(shriek, true) or 0.3
					Ability.CastPosition(shriek, aim)
					combat.next_shriek_cast = now + 0.55
					combat.next_shriek_turn = now + cp + latency() + 0.08
					combat.shriek_guard_until = now + cp + latency() + 0.12
					delay_order(now, shriek, 0.2)
					log(tag .. id)
					return true
				end
			end
		end
		return false
	end

	return false
end

local function try_ult_spells(me, target, now, engorging, pull_dest)
	if NPC.IsSilenced(me) then return false end
	if not target and not engorging then return false end
	local order = ui.order_ult:ListEnabled()
	for i = 1, #order do
		local id = order[i]
		if target or id == "bex_tendril" or id == "bex_cosmic_horrors" then
			if cast_spell_by_id(me, target or me, now, id, true, engorging, pull_dest) then
				return true
			end
		end
	end
	return false
end

local function try_pull_escape_items(me, dest, now)
	if NPC.HasState(me, S.MODIFIER_STATE_MUTED) or not dest then return false end
	local my_pos = Entity.GetAbsOrigin(me)
	local d_dest = dist_xy(my_pos.x, my_pos.y, dest.x, dest.y)
	if d_dest < 180 then return false end

	local function cast_nt(name)
		if not item_on(name) then return false end
		local item = get_item(me, name)
		if not can_item(me, item) then return false end
		Ability.CastNoTarget(item)
		delay_order(now, item, 0.08)
		log("pull item: " .. name)
		return true
	end

	local function cast_self(name)
		if not item_on(name) then return false end
		local item = get_item(me, name)
		if not can_item(me, item) then return false end
		Ability.CastTarget(item, me)
		delay_order(now, item, 0.08)
		log("pull item: " .. name)
		return true
	end

	local function cast_pos(name, max_r, min_d)
		if not item_on(name) or d_dest < (min_d or 280) then return false end
		local item = get_item(me, name)
		if not can_item(me, item) then return false end
		local r = special(item, "blink_range", max_r) - 20
		local pos = clamp_to_range(my_pos, dest, 150, math.max(200, r))
		Ability.CastPosition(item, pos)
		delay_order(now, item, 0.08)
		log("pull item: " .. name)
		return true
	end

	local near_enemies = #enemies_in_radius(me, my_pos, 850, true)
	local close_enemies = #enemies_in_radius(me, my_pos, 700, true)
	local my_hp = hp_percent(me)
	local controlled = NPC.IsSilenced(me) or NPC.HasState(me, S.MODIFIER_STATE_ROOTED)
	local threat = near_enemies > 0 or my_hp <= 75
	local bkb_threat = controlled or close_enemies >= 2 or my_hp <= 60
	local dispel_threat = controlled or my_hp <= 60
	if bkb_threat and not NPC.HasState(me, S.MODIFIER_STATE_MAGIC_IMMUNE) and not NPC.HasState(me, S.MODIFIER_STATE_DEBUFF_IMMUNE) then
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

	if cast_pos("item_blink", 1200, 280) then return true end
	if cast_pos("item_fallen_sky", 1600, 350) then return true end

	local fwd = Entity.GetRotation(me):GetForward()
	if fwd and d_dest >= 250 and not is_in_forced_motion(me, now) then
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

local function handle_howling_mass(me, target, now)
	if not is_in_howling_mass(me) then return false end
	local player = Players.GetLocal()
	if not player then return true end
	local my_pos = Entity.GetAbsOrigin(me)
	if not my_pos then return true end
	if now < combat.engorge_cast_until then return true end
	local busy = NPC.IsChannellingAbility(me) or is_casting_phase(me)
	local can_act = now >= combat.next_order and not NPC.IsStunned(me) and not busy
	local allow_reflect = ui.combo_in_reflect:Get() or not (target and NPC.HasAnyModifier(target, DAMAGE_RETURN_MODIFIERS))

	if is_engorging(me, now) then
		local dest = find_pull_destination(me)
		if can_act then
			if try_pull_escape_items(me, dest, now) then return true end
			if allow_reflect then
				if try_team_and_hp_items(me, target, now) then return true end
				if try_ult_spells(me, target, now, true, dest) then return true end
			end
		end
		if not busy and now >= combat.next_move then
			Player.PrepareUnitOrders(
				player, U.DOTA_UNIT_ORDER_MOVE_TO_POSITION, nil, dest,
				nil, I.DOTA_ORDER_ISSUER_PASSED_UNIT_ONLY, me,
				false, false, false, false, "bex_engorge_pull", false
			)
			combat.next_move = now + 0.12
		end
		return true
	end

	if can_act and target then
		if try_team_and_hp_items(me, target, now) then return true end
		if allow_reflect then
			if try_offensive_items(me, target, now) then return true end
			if try_ult_spells(me, target, now, false, nil) then return true end
		end
	end

	if not busy and now >= combat.next_move then
		if target then
			local aim = predict_pos(target, 0.25 + latency()) or Entity.GetAbsOrigin(target)
			local dx, dy = aim.x - my_pos.x, aim.y - my_pos.y
			local len = math.sqrt(dx * dx + dy * dy)
			local roll_dest = aim
			if len > 1 then
				roll_dest = Vector(aim.x + (dx / len) * 220, aim.y + (dy / len) * 220, aim.z)
			end
			Player.PrepareUnitOrders(
				player, U.DOTA_UNIT_ORDER_MOVE_TO_POSITION, nil, roll_dest,
				nil, I.DOTA_ORDER_ISSUER_PASSED_UNIT_ONLY, me,
				false, false, false, false, "bex_ult_roll", false
			)
			combat.next_move = now + 0.12
		elseif ui.no_target_move:Get() == 1 and ui.move_to_cursor:Get() then
			local cursor = Input.GetWorldCursorPos()
			if cursor then
				Player.PrepareUnitOrders(
					player, U.DOTA_UNIT_ORDER_MOVE_TO_POSITION, nil, cursor,
					nil, I.DOTA_ORDER_ISSUER_PASSED_UNIT_ONLY, me,
					false, false, false, false, "bex_ult_cursor", false
				)
				combat.next_move = now + 0.12
			end
		end
	end
	return true
end

local function try_bex_abilities(me, target, now)
	if NPC.IsSilenced(me) then return false end
	local order = ui.abilities:ListEnabled()
	for i = 1, #order do
		if cast_spell_by_id(me, target, now, order[i], false, false, nil) then
			return true
		end
	end
	return false
end

local function is_shriek_active(me, shriek)
	if not shriek then return false end
	if GameRules.GetGameTime() < combat.shriek_guard_until then return true end
	if Ability.IsChannelling(shriek) then return true end
	local stop_ab = NPC.GetAbility(me, "bex_shriek_stop")
	if stop_ab and not Ability.IsHidden(stop_ab) then return true end
	return has_modifier_fragment(me, "shriek")
end

local function handle_shriek_channel(me, target, now)
	if is_in_howling_mass(me) then
		combat.shriek_lost_at = nil
		return false
	end
	local shriek = NPC.GetAbility(me, "bex_shriek")
	if not is_shriek_active(me, shriek) then
		combat.shriek_lost_at = nil
		return false
	end

	local shriek_range = cast_range(me, shriek, 1100) + 180
	local aim_target = find_shriek_target(me, target, shriek_range)

	if not aim_target then
		if ui.shriek_stop:Get() and now >= combat.shriek_guard_until then
			if not combat.shriek_lost_at then
				combat.shriek_lost_at = now
			elseif (now - combat.shriek_lost_at) >= 0.25 then
				local stop_ab = NPC.GetAbility(me, "bex_shriek_stop")
				if stop_ab and Ability.IsCastable(stop_ab, 0) then
					Ability.CastNoTarget(stop_ab)
					combat.shriek_lost_at = nil
					log("cast: bex_shriek_stop")
				end
			end
		end
		return true
	end

	combat.shriek_lost_at = nil
	if ui.shriek_turn:Get() and now >= combat.next_shriek_turn then
		local player = Players.GetLocal()
		local dist = dist_entities(me, aim_target)
		local aim = predict_pos(aim_target, dist / 1500 + latency()) or Entity.GetAbsOrigin(aim_target)
		if player and aim then
			Player.PrepareUnitOrders(
				player, U.DOTA_UNIT_ORDER_MOVE_TO_DIRECTION, nil, aim,
				nil, I.DOTA_ORDER_ISSUER_PASSED_UNIT_ONLY, me,
				false, false, false, false, "bex_shriek_aim", false
			)
			combat.next_shriek_turn = now + 0.05
		end
	end
	return true
end

local function do_hit_and_run(me, target, now)
	local player = Players.GetLocal()
	if not player then return end

	if not target then
		combat.await_attack_until = 0
		if ui.no_target_move:Get() == 1 and ui.move_to_cursor:Get() and now >= combat.next_move then
			local cursor = Input.GetWorldCursorPos()
			if cursor then
				Player.PrepareUnitOrders(
					player, U.DOTA_UNIT_ORDER_MOVE_TO_POSITION, nil, cursor,
					nil, I.DOTA_ORDER_ISSUER_PASSED_UNIT_ONLY, me,
					false, false, false, false, "bex_move_cursor", false
				)
				combat.next_move = now + 0.12
			end
		end
		return
	end

	local atk_range = NPC.GetAttackRange(me) + NPC.GetAttackRangeBonus(me)
	local dist = dist_entities(me, target)
	if not Entity.IsAlive(target) or dist > atk_range + 80 then
		combat.await_attack_until = 0
	end
	if is_ethereal(me) or is_ethereal(target) then
		combat.await_attack_until = 0
		if now >= combat.next_move and now >= combat.next_order then
			local cursor = Input.GetWorldCursorPos()
			if cursor then
				local my_pos = Entity.GetAbsOrigin(me)
				if my_pos and dist_xy(my_pos.x, my_pos.y, cursor.x, cursor.y) >= ui.min_move_distance:Get() then
					Player.PrepareUnitOrders(
						player, U.DOTA_UNIT_ORDER_MOVE_TO_POSITION, nil, cursor,
						nil, I.DOTA_ORDER_ISSUER_PASSED_UNIT_ONLY, me,
						false, false, false, false, "bex_ethereal_move", false
					)
					combat.next_move = now + 0.1
				end
			end
		end
		return
	end

	local invis_block = blocked_by_invis(me)
	local reflect_block = not ui.combo_in_reflect:Get() and NPC.HasAnyModifier(target, DAMAGE_RETURN_MODIFIERS)
	local can_atk = ui.auto_attack:Get() and not invis_block and not reflect_block and not NPC.HasState(me, S.MODIFIER_STATE_DISARMED)
	local spa = math.max(0.25, NPC.GetSecondsPerAttack(me, false) or 1.2)
	local pike_buff = NPC.GetModifier(me, "modifier_item_hurricane_pike_range") ~= nil

	if pike_buff and ui.hurricane_mode:Get() == 0 then
		if can_atk and now >= combat.next_attack and now >= combat.next_order then
			Player.PrepareUnitOrders(
				player, U.DOTA_UNIT_ORDER_ATTACK_TARGET, target, Vector(0, 0, 0),
				nil, I.DOTA_ORDER_ISSUER_PASSED_UNIT_ONLY, me,
				false, false, false, false, "bex_pike_attack", false
			)
			combat.next_attack = now + spa * 0.8
		end
		return
	end

	if can_atk and now >= combat.next_attack and now >= combat.await_attack_until and now >= combat.next_order and dist <= atk_range + 20 then
		Player.PrepareUnitOrders(
			player, U.DOTA_UNIT_ORDER_ATTACK_TARGET, target, Vector(0, 0, 0),
			nil, I.DOTA_ORDER_ISSUER_PASSED_UNIT_ONLY, me,
			false, false, false, false, "bex_attack", false
		)
		local atk_point = spa * (0.45 / 1.7)
		local turn_pad = 0.02
		local my_pos = Entity.GetAbsOrigin(me)
		local t_pos = Entity.GetAbsOrigin(target)
		local fwd = Entity.GetRotation(me):GetForward()
		if my_pos and t_pos and fwd then
			local dx, dy = t_pos.x - my_pos.x, t_pos.y - my_pos.y
			local len = math.sqrt(dx * dx + dy * dy)
			if len > 1 then
				local dot = fwd.x * (dx / len) + fwd.y * (dy / len)
				if dot < 0 then
					turn_pad = 0.22
				elseif dot < 0.9 then
					turn_pad = 0.14
				end
			end
		end
		local release_time = atk_point + turn_pad + latency() + 0.40
		combat.next_attack = now + spa
		combat.await_attack_until = now + release_time
		combat.next_move = combat.await_attack_until
		return
	end

	if not ui.hit_and_run:Get() or now < combat.await_attack_until or now < combat.next_move or now < combat.next_order then return end
	local move_style = ui.move_style:Get()
	if move_style == 0 then return end

	local my_pos = Entity.GetAbsOrigin(me)
	if not my_pos then return end
	local dest
	if move_style == 2 then
		dest = Input.GetWorldCursorPos()
	else
		local target_pos = Entity.GetAbsOrigin(target)
		if not target_pos then return end
		local keep_dist = atk_range * (ui.keep_distance:Get() / 100)
		local dx, dy = my_pos.x - target_pos.x, my_pos.y - target_pos.y
		local len = math.sqrt(dx * dx + dy * dy)
		if len < 1 then len = 1 end
		local nx, ny = dx / len, dy / len
		if ui.kiting:Get() and dist < keep_dist - 35 then
			dest = Vector(target_pos.x + nx * keep_dist, target_pos.y + ny * keep_dist, target_pos.z)
		elseif dist > keep_dist + 35 then
			dest = Vector(target_pos.x + nx * math.max(120, keep_dist - 40), target_pos.y + ny * math.max(120, keep_dist - 40), target_pos.z)
		end
	end

	if dest then
		local move_d = dist_xy(my_pos.x, my_pos.y, dest.x, dest.y)
		if move_d >= ui.min_move_distance:Get() then
			Player.PrepareUnitOrders(
				player, U.DOTA_UNIT_ORDER_MOVE_TO_POSITION, nil, dest,
				nil, I.DOTA_ORDER_ISSUER_PASSED_UNIT_ONLY, me,
				false, false, false, false, "bex_hnr_move", false
			)
			combat.next_move = now + 0.1
		end
	end
end

local function control_units(me, target, now)
	if now < combat.next_units then return end
	combat.next_units = now + 0.15

	local player = Players.GetLocal()
	if not player then return end
	local player_id = Player.GetPlayerID(player)

	if not target then
		if ui.no_target_move:Get() == 1 and ui.move_to_cursor:Get() then
			local cursor = Input.GetWorldCursorPos()
			if cursor then
				local search_r = ui.units_search_range:Get()
				local all = NPCs.GetAll()
				for i = 1, #all do
					local u = all[i]
					if u ~= me and Entity.IsAlive(u) and Entity.IsSameTeam(me, u)
						and not NPC.IsCourier(u)
						and Entity.IsControllableByPlayer(u, player_id)
						and NPC.GetUnitName(u) ~= "npc_dota_bex_tendril"
						and dist_entities(me, u) <= search_r then
						Player.PrepareUnitOrders(
							player, U.DOTA_UNIT_ORDER_MOVE_TO_POSITION, nil, cursor,
							nil, I.DOTA_ORDER_ISSUER_PASSED_UNIT_ONLY, u,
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

	local search_r = ui.units_search_range:Get()
	local target_pos = Entity.GetAbsOrigin(target)
	local all = NPCs.GetAll()
	local blockers = {}

	for i = 1, #all do
		local u = all[i]
		if u ~= me and Entity.IsAlive(u) and Entity.IsSameTeam(me, u)
			and not NPC.IsCourier(u)
			and Entity.IsControllableByPlayer(u, player_id)
			and dist_entities(target, u) <= search_r then
			local uname = NPC.GetUnitName(u)
			if uname == "npc_dota_bex_tendril" then
				local uid = Entity.GetIndex(u)
				local strike = NPC.GetAbility(u, "bex_tendril_strike")
				if strike and now >= (combat.unit_cd[uid] or 0) and Ability.IsCastable(strike, 0) and dist_entities(u, target) <= 800 then
					local aim = predict_pos(target, 0.36 + latency()) or target_pos
					Ability.CastPosition(strike, aim)
					combat.unit_cd[uid] = now + 0.5
				end
			else
				local cast_done = false
				local uid = Entity.GetIndex(u)
				if now >= (combat.unit_cd[uid] or 0) then
					for idx = 0, 5 do
						local ab = NPC.GetAbilityByIndex(u, idx)
						if ab and can_ability(u, ab) then
							local aname = Ability.GetName(ab)
							if ui.unit_abilities:Get(aname) then
								local beh = Ability.GetBehavior(ab, false) or 0
								local tteam = Ability.GetTargetTeam(ab, false) or 0
								local d = dist_entities(u, target)
								if (beh & Enum.AbilityBehavior.DOTA_ABILITY_BEHAVIOR_NO_TARGET) ~= 0 then
									local aoer = special(ab, "radius", 250)
									if d <= aoer then
										Ability.CastNoTarget(ab)
										combat.unit_cd[uid] = now + 0.5
										cast_done = true
										break
									end
								elseif (beh & Enum.AbilityBehavior.DOTA_ABILITY_BEHAVIOR_POINT) ~= 0 then
									local r = cast_range(u, ab, 600)
									if d <= r then
										local aim = predict_pos(target, 0.25 + latency()) or target_pos
										Ability.CastPosition(ab, aim)
										combat.unit_cd[uid] = now + 0.5
										cast_done = true
										break
									end
								elseif (tteam & Enum.TargetTeam.DOTA_UNIT_TARGET_TEAM_FRIENDLY) ~= 0 then
									if dist_entities(u, me) <= cast_range(u, ab, 600) then
										if aname ~= "forest_troll_high_priest_heal" or hp_percent(me) < 95 then
											Ability.CastTarget(ab, me)
											combat.unit_cd[uid] = now + 0.5
											cast_done = true
											break
										end
									end
								elseif d <= cast_range(u, ab, 600) then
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
	local surround = ui.surround_enemy:Get()
	local fwd = Entity.GetRotation(target):GetForward()
	local pred_pos = predict_pos(target, 0.25 + latency()) or target_pos

	for i = 1, count do
		local u = blockers[i]
		local d_target = dist_entities(u, target)
		if use_block and surround and d_target <= 320 then
			local angle = ((i - 1) / count) * math.pi * 2
			local spot = Vector(pred_pos.x + math.cos(angle) * 75, pred_pos.y + math.sin(angle) * 75, pred_pos.z)
			local ux, uy = Entity.GetAbsOriginXYZ(u)
			if ux and dist_xy(ux, uy, spot.x, spot.y) > 45 then
				Player.PrepareUnitOrders(
					player, U.DOTA_UNIT_ORDER_MOVE_TO_POSITION, nil, spot,
					nil, I.DOTA_ORDER_ISSUER_PASSED_UNIT_ONLY, u,
					false, false, false, false, "bex_unit_surround", false
				)
			else
				Player.PrepareUnitOrders(
					player, U.DOTA_UNIT_ORDER_ATTACK_TARGET, target, Vector(0, 0, 0),
					nil, I.DOTA_ORDER_ISSUER_PASSED_UNIT_ONLY, u,
					false, false, false, false, "bex_unit_attack", false
				)
			end
		elseif use_block and NPC.IsRunning(target) and fwd and d_target <= 260 then
			local ahead = Vector(pred_pos.x + fwd.x * 95, pred_pos.y + fwd.y * 95, pred_pos.z)
			local ux, uy = Entity.GetAbsOriginXYZ(u)
			if ux and dist_xy(ux, uy, ahead.x, ahead.y) > 55 then
				Player.PrepareUnitOrders(
					player, U.DOTA_UNIT_ORDER_MOVE_TO_POSITION, nil, ahead,
					nil, I.DOTA_ORDER_ISSUER_PASSED_UNIT_ONLY, u,
					false, false, false, false, "bex_unit_block", false
				)
			else
				Player.PrepareUnitOrders(
					player, U.DOTA_UNIT_ORDER_ATTACK_TARGET, target, Vector(0, 0, 0),
					nil, I.DOTA_ORDER_ISSUER_PASSED_UNIT_ONLY, u,
					false, false, false, false, "bex_unit_attack", false
				)
			end
		else
			Player.PrepareUnitOrders(
				player, U.DOTA_UNIT_ORDER_ATTACK_TARGET, target, Vector(0, 0, 0),
				nil, I.DOTA_ORDER_ISSUER_PASSED_UNIT_ONLY, u,
				false, false, false, false, "bex_unit_attack", false
			)
		end
	end
end

local function is_meteor_active(me, now)
	if now < combat.meteor_guard_until then return true end
	for _, mname in ipairs({ "item_starforge", "item_meteor_hammer" }) do
		local it = get_item(me, mname)
		if it and Ability.IsChannelling(it) then
			return true
		end
	end
	return false
end

local function run_combo(me, target, now)
	if not me or not Entity.IsAlive(me) then return end
	update_motion(me, now)

	if handle_shriek_channel(me, target, now) then
		control_units(me, target, now)
		return
	end

	if is_meteor_active(me, now) then
		control_units(me, target, now)
		return
	end

	if handle_howling_mass(me, target, now) then
		control_units(me, target, now)
		return
	end

	if not target then
		control_units(me, nil, now)
		do_hit_and_run(me, nil, now)
		return
	end

	control_units(me, target, now)

	local allow_reflect = ui.combo_in_reflect:Get() or not NPC.HasAnyModifier(target, DAMAGE_RETURN_MODIFIERS)

	if now >= combat.next_order and not NPC.IsChannellingAbility(me) and not is_casting_phase(me) and not NPC.IsStunned(me) then
		if allow_reflect and try_blink(me, target, now) then return end
		if try_team_and_hp_items(me, target, now) then return end
		if allow_reflect then
			if try_offensive_items(me, target, now) then return end
			if try_bex_abilities(me, target, now) then return end
		end
	end

	if not is_casting_phase(me) then
		do_hit_and_run(me, target, now)
	end
end

local updater = {
	busy = false,
	checked = false,
	remote_ver = nil,
	remote_body = nil,
	remote_history = {},
	local_history = {
		{
			ver = "1.4.4",
			ru = {
				"Исправлен срыв и двойной каст Engorge: отдельный engorge_cast_until и проверка кастера Modifier.GetCaster вместо слепого engorge_until",
				"Убран спам bex_shriek_aim во время cast point 3-го скилла и добавлена пауза bex_ult_roll после no-target Shriek в ульте",
				"В cast_ally_item добавлена проверка активных баффов Glimmer/Solar/Pavise/Lotus против двойных сейвов",
				"AoE/ground и self-предметы (Veil, Gleipnir, Blood Grenade, Fallen Sky, Meteor/Starforge, chase-форс) теперь работают сквозь Lotus/Linken",
				"Mask of Madness проверяет готовность всех 6 способностей Bex, добавлены nil-гарды, сброс await_attack_until при потере цели и тайминг Eul's >= 1.9с",
				"Уточнено описание Mirror Shield в Сбитии Linken, добавлены бережные проверки для Refresher и BKB/Manta/Disperser при выносе в Engorge",
				"В control_units ограничен радиус движения к курсору, расширены слоты скиллов до 0..5 и добавлен предикт bodyblock; возвращён fallback на себя в Eldritch Grasp, удалён мёртвый engorge_until и добавлен разовый debug-лог модификаторов Madness",
			},
			en = {
				"Fixed Engorge cancel and double-cast: split engorge_cast_until and check Modifier.GetCaster instead of blind engorge_until",
				"Stopped bex_shriek_aim spam during 3rd spell cast point and delayed bex_ult_roll after ult Shriek cast",
				"Added active buff checks in cast_ally_item (Glimmer/Solar/Pavise/Lotus) to prevent duplicate saves",
				"AoE/ground and self items (Veil, Gleipnir, Blood Grenade, Fallen Sky, Meteor/Starforge, chase push) now bypass Lotus/Linken blocks",
				"Mask of Madness now checks all 6 Bex abilities, added nil guards, early await_attack_until reset, and Eul's window >= 1.9s",
				"Clarified Mirror Shield label in Linken Breaker, added conservative checks for Refresher and BKB/Manta/Disperser during Engorge pull",
				"Scoped control_units cursor move to search range, extended ability scan to slots 0..5, predicted bodyblock positions, restored solo self-fallback in Eldritch Grasp, removed dead engorge_until, and added one-shot madness modifier debug logging",
			},
		},
		{
			ver = "1.4.3",
			ru = {
				"Исправлен Starforge (был CastTarget вместо CastPosition) и добавлена общая логика Meteor Hammer / Starforge (работает и во время Howling Mass, кроме выноса в Engorge, с защитой канала)",
				"В Настройки предметов добавлен переключатель Использовать Refresher с gear-настройками (только скиллы, мин. врагов, HP и мана)",
				"Исправлен запуск Meteor Hammer / Starforge: учёт Hex (Sheepstick), любой контроль/замедление, полёт Gleipnir/Atos, кластер >=2 врагов, защита канала meteor_guard_until и сохранение цели в Eul's/Wind Waker",
				"Панель Что нового? стала компактнее (макс. ширина 520px) с переносом длинных строк",
			},
			en = {
				"Fixed Starforge (was CastTarget instead of CastPosition) and added unified Meteor Hammer / Starforge logic (works during Howling Mass, paused while pulling in Engorge, with channel protection)",
				"Added Use Refresher toggle with gear conditions in Items Settings (abilities only, min enemies, HP, and mana)",
				"Fixed Meteor Hammer / Starforge triggering: counts Hex (Sheepstick), any CC/slow, incoming Gleipnir/Atos root, 2+ enemy clumps, protects channel with meteor_guard_until, and keeps cycloned targets for Eul's/Wind Waker timing",
				"Made What's new panel more compact (max width 520px) with automatic word wrapping",
			},
		},
		{
			ver = "1.4.2",
			ru = {
				"Исправлен краш OnDraw при нейтральном предмете (не передавалась theme в draw_pill)",
				"Исправлен сброс hud_cache в clear_match, индексация слотов Ability0..6, перезапись callback языка и опечатка ВКЛ/ВЫКЛ",
				"Усилена логика боя: Linken не блокирует остальные предметы, разделены Linken и Lotus/Counterspell, убран авто-сайленс от Mask of Madness",
				"Сокращены слепые таймеры shriek_guard_until, engorge_until и item_cd, сейвы и движение работают при Blade Mail",
				"Исправлены pick_grasp_unit, проверки дебаффов DoT-предметов, условие Meteor Hammer, мёртвая зона кайта и unit_cd для tendril",
				"Исправлен орб-волк в Hit & Run (включая To cursor): ожидание вылета снаряда через OnProjectile, учёт AttackAnimationPoint, поворота и пинга",
				"В панели Что нового? иконка Bex заменена на портрет героя с рамкой",
				"Убран дубль порядка скиллов в Вне ульты: приоритет теперь задаётся перетаскиванием иконок в Способности",
			},
			en = {
				"Fixed OnDraw crash with neutral item (missing theme arg in draw_pill)",
				"Fixed hud_cache reset in clear_match, Ability0..6 slot indexing, overwritten language callback, and RU LMB label typo",
				"Fixed combat logic: Linken no longer aborts all items, split Linken vs Lotus/Counterspell, prevented Mask of Madness self-silence",
				"Shortened blind shriek_guard_until, engorge_until, and item_cd timers, kept saves and movement active into Blade Mail",
				"Fixed pick_grasp_unit fallback, DoT item debuff checks, Meteor Hammer CC condition, kite deadzone, and tendril unit_cd",
				"Fixed Hit & Run orb-walking (including To cursor): waits for projectile launch via OnProjectile with AttackAnimationPoint, turn, and latency timing",
				"Replaced Bex icon with the framed hero portrait inside the What's new panel",
				"Removed duplicate spell order in Outside ultimate: priority is now configured by dragging icons in Abilities",
			},
		},
		{
			ver = "1.4.1",
			ru = {
				"Обновлён дизайн HUD-индикаторов: цвет ON и обводка синхронизируются с акцентом темы чита, добавлены скругление и тень для читаемости",
			},
			en = {
				"Updated HUD indicator visuals: ON text and border sync with the cheat theme accent, added rounded corners and subtle shadow for readability",
			},
		},
		{
			ver = "1.4.0",
			ru = {
				"Исправлен индикатор способностей и предметов: скрывается при выборе другого юнита/врага/курьера, не сбивает позиции на своём герое и не дёргает Panorama каждые 10 сек (убраны микрофризы)",
			},
			en = {
				"Fixed abilities and items indicator: hides when selecting another unit/enemy/courier, stops misaligning hero slots, and caches Panorama bounds without periodic 10s refreshes (eliminated stutters)",
			},
		},
		{
			ver = "1.3.9",
			ru = {
				"Улучшена логика Shriek of Shuggoth вне ульты: если на цели уже есть Потеря рассудка, луч переключается на ближайшего врага без него без смены цели комбо, а если таких врагов нет и включён Автостоп Shriek, канал отменяется",
			},
			en = {
				"Improved non-ult Shriek of Shuggoth: if the target already has Madness debuff, aims at the nearest enemy without it without changing combo target, and cancels the channel if none are nearby and Auto-stop Shriek is enabled",
			},
		},
		{
			ver = "1.3.8",
			ru = {
				"Исправлен критический баг с Caduceus и Force Staff: проверка полёта теперь смотрит только активные модификаторы modifier_item_forcestaff_active и modifier_item_hurricane_pike_active вместо пассивного modifier_item_caduceus",
			},
			en = {
				"Fixed critical bug with Caduceus and Force Staff: forced motion check now matches only active modifiers modifier_item_forcestaff_active and modifier_item_hurricane_pike_active instead of passive modifier_item_caduceus",
			},
		},
		{
			ver = "1.3.7",
			ru = {
				"Усилена защита от взаимного сбития скиллов и предметов (Meteor Hammer, Manta, Blink, Engorge, Howling Mass)",
				"do_hit_and_run и атаки теперь ждут combat.next_order, добавлена единая проверка is_in_forced_motion",
				"delay_order учитывает пинг для направленных предметов, а is_casting_phase проверяет также слоты предметов",
			},
			en = {
				"Strengthened anti-cancel protection between spells and items (Meteor Hammer, Manta, Blink, Engorge, Howling Mass)",
				"do_hit_and_run and attacks now wait for combat.next_order, added unified is_in_forced_motion check",
				"delay_order accounts for latency on directional items and is_casting_phase also checks item slots",
			},
		},
		{
			ver = "1.3.6",
			ru = {
				"Исправлен срыв Shriek of Shuggoth во время полёта от Hurricane Pike, Force Staff и Caduceus",
			},
			en = {
				"Fixed Shriek of Shuggoth canceling during Hurricane Pike, Force Staff, and Caduceus push movement",
			},
		},
		{
			ver = "1.3.5",
			ru = {
				"Усилена защита старта Shriek of Shuggoth и добавлен разовый лог состояния канала для диагностики",
			},
			en = {
				"Strengthened Shriek of Shuggoth cast guard and added one-shot channel state debug log",
			},
		},
		{
			ver = "1.3.4",
			ru = {
				"Исправлена отмена Shriek of Shuggoth (3-й скилл) другими предметами и скиллами во время старта каста",
				"Добавлена защита shriek_guard_until и убраны микроподрагивания Hit & Run между приказами",
			},
			en = {
				"Fixed Shriek of Shuggoth (3rd spell) getting canceled by items/spells during cast startup",
				"Added shriek_guard_until lock and removed Hit & Run micro-jitter between orders",
			},
		},
		{
			ver = "1.3.3",
			ru = {
				"Во время ульты Howling Mass без цели Bex теперь катится за курсором вместо остановки",
			},
			en = {
				"During Howling Mass without a target, Bex now rolls toward the cursor instead of standing still",
			},
		},
		{
			ver = "1.3.2",
			ru = {
				"В форме Бесплотности (у себя или у врага) герой бегает за курсором и продолжает кастить комбо без автоатак",
			},
			en = {
				"While Ethereal (self or target), Bex follows the cursor and keeps casting combo without auto-attacking",
			},
		},
		{
			ver = "1.3.1",
			ru = {
				"Исправлен Контроллер юнитов: курьер больше не участвует в комбо и не бегает к курсору",
				"Убраны ситуативные предметы из Использования предметов (Wand, Stick, Faerie Fire, Holy Locket, Pavise)",
				"Добавлен Crella's Crozier (item_crellas_crozier) в Полу-важные, в комбо и при выносе в Engorge",
			},
			en = {
				"Fixed Unit Controller: courier is no longer controlled in combo or moved to cursor",
				"Removed situational items from Items Usage (Wand, Stick, Faerie Fire, Holy Locket, Pavise)",
				"Added Crella's Crozier (item_crellas_crozier) to Semi-Important, combo, and Engorge pull escape",
			},
		},
		{
			ver = "1.3.0",
			ru = {
				"Добавлены Caduceus, Force Staff, Glimmer Cape, Lotus Orb, Pavise, Holy Locket, Wand, Stick, Faerie Fire, Ghost, Cyclone, Wind Waker, Refresher",
				"Ускорено комбо: мгновенная связка предметов без пауз через персональный анти-спам combat.item_cd",
				"Добавлена защита от отмены кастпойнта через Ability.IsInAbilityPhase",
				"Caduceus и Force Staff поддержаны в Linken Breaker, режиме оттолкнуть/догнать и при выносе в Engorge",
			},
			en = {
				"Added Caduceus, Force Staff, Glimmer Cape, Lotus Orb, Pavise, Holy Locket, Wand, Stick, Faerie Fire, Ghost, Cyclone, Wind Waker, Refresher",
				"Faster combo chaining with per-item anti-spam combat.item_cd instead of stalling the whole combo",
				"Added cast-point cancellation protection via Ability.IsInAbilityPhase",
				"Supported Caduceus and Force Staff in Linken Breaker, push/chase modes, and Engorge pull escape",
			},
		},
		{
			ver = "1.2.0",
			ru = {
				"Исправлен Hurricane Pike: в режиме Оттолкнуть тратит все заряды атак без сближения, в Догнать толкает себя к цели",
				"Контроллер юнитов теперь ведёт всех подконтрольных юнитов к курсору, если цели нет",
				"Добавлены командные сейв/хил предметы: Glimmer Cape, Solar Crest/Pavise, Lotus Orb, Holy Locket/Wand",
			},
			en = {
				"Fixed Hurricane Pike: Push spends all bonus range attacks without chasing, Chase pushes self toward target",
				"Unit Controller now moves controlled summons together to cursor when there is no target",
				"Added team save/heal items: Glimmer Cape, Solar Crest/Pavise, Lotus Orb, Holy Locket/Wand",
			},
		},
		{
			ver = "1.1.2",
			ru = {
				"Исправлена проверка радиуса Eldritch Grasp (tentacle_range вместо latch_range + запас на задержку)",
			},
			en = {
				"Fixed Eldritch Grasp hit radius check (tentacle_range instead of latch_range + delay margin)",
			},
		},
		{
			ver = "1.1.1",
			ru = {
				"Исправлено отслеживание цели во время Shriek of Shuggoth (3-й скилл)",
				"Ускорено наведение (20 Гц) и учтено время полёта луча при предикте",
			},
			en = {
				"Fixed target tracking during Shriek of Shuggoth (3rd spell)",
				"Faster aim updates (20 Hz) with projectile travel-time prediction",
			},
		},
		{
			ver = "1.1.0",
			ru = {
				"Поиск цели переведён на радиус от курсора с гистерезисом в режиме Фиксации",
				"Исправлен каст Shriek of Shuggoth (NO_TARGET) во время Howling Mass и спам в логе",
				"Добавлены предметы для быстрого выноса врагов к союзникам/фонтану в Engorge",
				"Учтён пинг в задержках приказов для устранения двойных кастов и убран лишний код",
			},
			en = {
				"Switched target search to cursor-centered radius with Lock-mode hysteresis",
				"Fixed Shriek of Shuggoth (NO_TARGET) cast during Howling Mass and log spam",
				"Added pull/escape items to carry engorged enemies to allies or fountain",
				"Added latency compensation to order delay to stop double-casts and cleaned dead keys",
			},
		},
		{
			ver = "1.0.1",
			ru = {
				"Исправлены баги с поиском цели на низком радиусе и отображением панели Что нового?",
				"Улучшена логика комбо, переката в Howling Mass и утаскивания после Engorge",
				"Полная синхронизация панели с темой чита, прозрачностью и Menu Blur Factor",
				"Добавлено переключение истории версий прямо в панели Что нового?",
			},
			en = {
				"Fixed target search at low radius and What's new panel layout",
				"Improved combo logic, Howling Mass rolling, and Engorge pull behavior",
				"Full panel sync with cheat theme colors, opacity, and Menu Blur Factor",
				"Added version history navigation inside What's new panel",
			},
		},
		{
			ver = "1.0.0",
			ru = {
				"Первый релиз Bex: меню, раздельный порядок скиллов вне и во время ульты",
				"Предметы, Linken/Lotus breaker, Hit & Run, кайтинг и контроль юнитов",
				"HUD-индикаторы с переключением ЛКМ/СКМ и автообновление через GitHub",
			},
			en = {
				"Initial Bex release: menu, separate spell order outside and during ultimate",
				"Items, Linken/Lotus breaker, Hit & Run, kiting, and unit controller",
				"HUD indicators with LMB/MMB toggle and GitHub auto-updater",
			},
		},
	},
	history_index = 1,
	panel_open = false,
	panel_alpha = 0,
	panel_rect = nil,
	close_rect = nil,
	prev_rect = nil,
	next_rect = nil,
	hero_img = nil,
	hero_is_portrait = false,
	title_font = nil,
	body_font = nil,
	status_key = "bex_upd_idle",
}

function updater.parse_version(text)
	return text and text:match('local%s+SCRIPT_VERSION%s*=%s*"([%d%.]+)"') or nil
end

function updater.compare_versions(a, b)
	local pa, pb = {}, {}
	for n in (a or "0"):gmatch("%d+") do pa[#pa + 1] = tonumber(n) or 0 end
	for n in (b or "0"):gmatch("%d+") do pb[#pb + 1] = tonumber(n) or 0 end
	local len = math.max(#pa, #pb)
	for i = 1, len do
		local va, vb = pa[i] or 0, pb[i] or 0
		if va > vb then return 1 end
		if va < vb then return -1 end
	end
	return 0
end

function updater.parse_changelog(text)
	local entries = {}
	local block = text and text:match("%-%-%s*CHANGELOG_START(.-)%-%-%s*CHANGELOG_END") or nil
	if not block then return entries end
	local current
	for line in block:gmatch("[^\r\n]+") do
		local v = line:match("^%s*%-%-%s*ver:%s*([%d%.]+)%s*$")
		if v then
			current = { ver = v, ru = {}, en = {} }
			entries[#entries + 1] = current
		else
			if not current then
				current = { ver = updater.parse_version(text) or SCRIPT_VERSION, ru = {}, en = {} }
				entries[#entries + 1] = current
			end
			local r = line:match("^%s*%-%-%s*ru:%s*(.+)%s*$")
			local e = line:match("^%s*%-%-%s*en:%s*(.+)%s*$")
			if r and r ~= "" then current.ru[#current.ru + 1] = r end
			if e and e ~= "" then current.en[#current.en + 1] = e end
		end
	end
	return entries
end

function updater.active_history()
	if #updater.remote_history > 0 and updater.remote_ver then
		local cmp = updater.compare_versions(updater.remote_ver, SCRIPT_VERSION)
		if cmp > 0 or (cmp == 0 and #updater.remote_history >= #updater.local_history) then
			return updater.remote_history
		end
	end
	return updater.local_history
end

function updater.wrap_text(font, font_sz, text, max_w)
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
	if cur ~= "" then
		lines[#lines + 1] = cur
	end
	return #lines > 0 and lines or { "" }
end

function updater.active_notes()
	local is_ru = localization.GetLanguage() == "ru"
	local hist = updater.active_history()
	local idx = clamp(updater.history_index, 1, math.max(1, #hist))
	updater.history_index = idx
	local entry = hist[idx]
	if not entry then return {}, SCRIPT_VERSION, idx, 0 end
	local list = is_ru and entry.ru or entry.en
	return list, entry.ver, idx, #hist
end

function updater.refresh_labels()
	ui.upd_version_lbl:ForceLocalization(string.format(L("bex_upd_version"), SCRIPT_VERSION))
	if updater.status_key == "bex_upd_available" or updater.status_key == "bex_upd_downloading" then
		ui.upd_status_lbl:ForceLocalization(string.format(L(updater.status_key), updater.remote_ver or SCRIPT_VERSION))
	else
		ui.upd_status_lbl:ForceLocalization(L(updater.status_key))
	end
end

function updater.check()
	if updater.busy then return end
	updater.busy = true
	updater.checked = true
	updater.status_key = "bex_upd_checking"
	ui.upd_check_btn:Disabled(true)
	ui.upd_apply_btn:Disabled(true)
	updater.refresh_labels()

	local url = UPDATE_URL .. "?t=" .. tostring(os.time())
	HTTP.Request("GET", url, { timeout = 12 }, function(res)
		updater.busy = false
		ui.upd_check_btn:Disabled(false)
		local code = tonumber(res and res.code) or 0
		local body = res and res.response or ""
		if code ~= 200 or #body < 1000 then
			updater.status_key = "bex_upd_error"
			updater.refresh_labels()
			log("update check failed: HTTP " .. tostring(code))
			return
		end
		local remote_ver = updater.parse_version(body)
		if not remote_ver then
			updater.status_key = "bex_upd_error"
			updater.refresh_labels()
			log("update check failed: version marker not found")
			return
		end
		updater.remote_ver = remote_ver
		updater.remote_body = body
		updater.remote_history = updater.parse_changelog(body)
		updater.history_index = 1
		if updater.compare_versions(remote_ver, SCRIPT_VERSION) > 0 then
			updater.status_key = "bex_upd_available"
			ui.upd_apply_btn:Disabled(false)
		else
			updater.status_key = "bex_upd_up_to_date"
			ui.upd_apply_btn:Disabled(true)
		end
		updater.refresh_labels()
		log("update check done: local=" .. SCRIPT_VERSION .. " remote=" .. remote_ver)
	end)
end

function updater.apply()
	if updater.busy or not updater.remote_body or not updater.remote_ver then return end
	local body = updater.remote_body
	if #body < 2000 or not body:find("qLocalization", 1, true) or not body:find("return script", 1, true) then
		updater.status_key = "bex_upd_error"
		updater.refresh_labels()
		return
	end
	updater.status_key = "bex_upd_downloading"
	updater.refresh_labels()

	local cheat_dir = Engine.GetCheatDirectory()
	local path = (cheat_dir and cheat_dir ~= "" and (cheat_dir .. "/scripts/Bex.lua")) or "scripts/Bex.lua"
	local file = io.open(path, "wb")
	if not file then
		updater.status_key = "bex_upd_write_err"
		updater.refresh_labels()
		log("update write failed: " .. path)
		return
	end
	file:write(body)
	file:close()
	log("updated to v" .. updater.remote_ver .. ", reloading")
	Engine.ReloadScriptSystem()
end

function updater.toggle_panel()
	updater.panel_open = not updater.panel_open
end

function updater.with_alpha(c, a)
	if not c then return Color(255, 255, 255, math.floor(clamp(a, 0, 255))) end
	return Color(c.r, c.g, c.b, math.floor(clamp(a, 0, 255)))
end

function updater.ensure_assets()
	if not updater.hero_img then
		local portrait = Render.LoadImage(HERO_PORTRAIT)
		if portrait and portrait ~= 0 then
			updater.hero_img = portrait
			updater.hero_is_portrait = true
		else
			updater.hero_img = Render.LoadImage(HERO_ICON)
			updater.hero_is_portrait = false
		end
	end
	if not updater.title_font then
		updater.title_font = Render.LoadFont("Inter", Enum.FontCreate.FONTFLAG_ANTIALIAS, Enum.FontWeight.BOLD)
	end
	if not updater.body_font then
		updater.body_font = Render.LoadFont("Segoe UI", Enum.FontCreate.FONTFLAG_ANTIALIAS, Enum.FontWeight.NORMAL)
	end
end

local menu_blur_widget = Menu.Find("SettingsHidden", "", "", "", "Visual", "Menu Blur Factor")

function updater.draw_panel()
	local dt = math.min(0.1, GlobalVars.GetAbsFrameTime() or 0.016)
	local target_a = updater.panel_open and 1 or 0
	updater.panel_alpha = updater.panel_alpha + (target_a - updater.panel_alpha) * (1 - math.exp(-dt * 12))
	if updater.panel_alpha < 0.02 then
		updater.panel_rect = nil
		updater.close_rect = nil
		updater.prev_rect = nil
		updater.next_rect = nil
		return
	end

	updater.ensure_assets()
	if not updater.body_font or not updater.title_font then return end
	local screen = Render.ScreenSize()
	local a = updater.panel_alpha
	local notes, ver, idx, total = updater.active_notes()

	local img_w = updater.hero_is_portrait and 128 or 56
	local img_h = updater.hero_is_portrait and 72 or 56
	local w = math.floor(math.max(420, math.min(520, screen.x * 0.85)))
	local text_max_w = w - 64
	local wrapped_notes = {}
	local line_h = 18
	local note_gap = 6
	local notes_h = 0
	for i = 1, #notes do
		local lines = updater.wrap_text(updater.body_font, 13, notes[i], text_max_w)
		wrapped_notes[i] = lines
		notes_h = notes_h + #lines * line_h + note_gap
	end
	if #wrapped_notes == 0 then
		notes_h = line_h + note_gap
	end
	local h = 110 + img_h + notes_h + 44
	local x = math.floor((screen.x - w) * 0.5)
	local y = math.floor((screen.y - h) * 0.5)
	local p_start = Vec2(x, y)
	local p_end = Vec2(x + w, y + h)
	updater.panel_rect = { x = x, y = y, w = w, h = h }

	local primary = Menu.Style("primary") or Color(216, 152, 152, 255)
	local bg_base = Menu.Style("popup_background") or Menu.Style("main_background") or Color(20, 18, 20, 225)
	local outline = Menu.Style("popup_border") or Menu.Style("outline") or Color(70, 62, 66, 180)
	local sep_c = Menu.Style("separator") or outline
	local text_c = Menu.Style("active_widgets_text") or Color(242, 238, 240, 255)
	local dim_c = Menu.Style("primary_widgets_text") or Color(205, 198, 202, 255)
	local btn_bg = Menu.Style("button_background") or primary
	local btn_border = Menu.Style("outline") or primary

	local blur_factor = menu_blur_widget and menu_blur_widget:Get() or 0
	local bg_alpha = (bg_base.a or 225) * a
	if blur_factor > 0 and bg_alpha < 250 then
		Render.Blur(p_start, p_end, blur_factor, a, 12)
	end
	Render.FilledRect(p_start, p_end, updater.with_alpha(bg_base, bg_alpha), 12)
	Render.Rect(p_start, p_end, updater.with_alpha(outline, (outline.a or 180) * a), 12, Enum.DrawFlags.None, 1)

	local icon_x = math.floor(x + (w - img_w) * 0.5)
	local icon_y = y + 20
	if updater.hero_img and updater.hero_img ~= 0 then
		local r = updater.hero_is_portrait and 8 or 12
		Render.Image(updater.hero_img, Vec2(icon_x, icon_y), Vec2(img_w, img_h), Color(255, 255, 255, math.floor(255 * a)), r)
		if updater.hero_is_portrait then
			Render.Rect(Vec2(icon_x, icon_y), Vec2(icon_x + img_w, icon_y + img_h), updater.with_alpha(outline, (outline.a or 180) * a), r, Enum.DrawFlags.None, 1)
		end
	end

	local title = "Bex"
	local title_ts = Render.TextSize(updater.title_font, 20, title)
	Render.Text(updater.title_font, 20, title, Vec2(math.floor(x + (w - title_ts.x) * 0.5), icon_y + img_h + 8), updater.with_alpha(text_c, (text_c.a or 255) * a))

	local sub = string.format("%s  ·  v%s", L("bex_upd_panel_sub"), ver)
	local sub_ts = Render.TextSize(updater.body_font, 13, sub)
	local sub_x = math.floor(x + (w - sub_ts.x) * 0.5)
	local sub_y = icon_y + img_h + 32
	Render.Text(updater.body_font, 13, sub, Vec2(sub_x, sub_y), updater.with_alpha(primary, (primary.a or 240) * a))

	updater.prev_rect = nil
	updater.next_rect = nil
	local mx, my = Input.GetCursorPos()
	if total > 1 then
		local nav_sz = 20
		local prev_x = sub_x - nav_sz - 10
		local next_x = sub_x + math.ceil(sub_ts.x) + 10
		local nav_y = sub_y - 2
		local can_prev = idx < total
		local can_next = idx > 1

		updater.prev_rect = { x = prev_x, y = nav_y, w = nav_sz, h = nav_sz }
		updater.next_rect = { x = next_x, y = nav_y, w = nav_sz, h = nav_sz }

		local ph = can_prev and point_in_rect(mx, my, updater.prev_rect)
		local nh = can_next and point_in_rect(mx, my, updater.next_rect)

		local p_col = can_prev and (ph and primary or text_c) or dim_c
		local n_col = can_next and (nh and primary or text_c) or dim_c
		local p_a = (can_prev and 220 or 90) * a
		local n_a = (can_next and 220 or 90) * a

		Render.FilledRect(Vec2(prev_x, nav_y), Vec2(prev_x + nav_sz, nav_y + nav_sz), updater.with_alpha(ph and (Menu.Style("button_active_background") or primary) or btn_bg, (ph and 140 or 80) * a), 5)
		Render.FilledRect(Vec2(next_x, nav_y), Vec2(next_x + nav_sz, nav_y + nav_sz), updater.with_alpha(nh and (Menu.Style("button_active_background") or primary) or btn_bg, (nh and 140 or 80) * a), 5)

		local l_ts = Render.TextSize(updater.title_font, 11, "<")
		local r_ts = Render.TextSize(updater.title_font, 11, ">")
		Render.Text(updater.title_font, 11, "<", Vec2(math.floor(prev_x + (nav_sz - l_ts.x) * 0.5), math.floor(nav_y + (nav_sz - l_ts.y) * 0.5)), updater.with_alpha(p_col, p_a))
		Render.Text(updater.title_font, 11, ">", Vec2(math.floor(next_x + (nav_sz - r_ts.x) * 0.5), math.floor(nav_y + (nav_sz - r_ts.y) * 0.5)), updater.with_alpha(n_col, n_a))
	end

	local div_y = icon_y + img_h + 56
	Render.FilledRect(Vec2(x + 24, div_y), Vec2(x + w - 24, div_y + 1), updater.with_alpha(sep_c, (sep_c.a or 140) * a), 0)

	local ny = div_y + 14
	for i = 1, #wrapped_notes do
		local lines = wrapped_notes[i]
		for j = 1, #lines do
			if j == 1 then
				Render.FilledRect(Vec2(x + 26, ny + 6), Vec2(x + 31, ny + 11), updater.with_alpha(primary, (primary.a or 235) * a), 2)
			end
			Render.Text(updater.body_font, 13, lines[j], Vec2(x + 40, ny), updater.with_alpha(dim_c, (dim_c.a or 245) * a))
			ny = ny + line_h
		end
		ny = ny + note_gap
	end

	local btn_w, btn_h = 112, 30
	local bx = math.floor(x + (w - btn_w) * 0.5)
	local by = y + h - btn_h - 14
	updater.close_rect = { x = bx, y = by, w = btn_w, h = btn_h }
	local hover = point_in_rect(mx, my, updater.close_rect)
	local btn_fill = hover and (Menu.Style("button_active_background") or primary) or btn_bg
	Render.FilledRect(Vec2(bx, by), Vec2(bx + btn_w, by + btn_h), updater.with_alpha(btn_fill, (btn_fill.a or 140) * a), 8)
	Render.Rect(Vec2(bx, by), Vec2(bx + btn_w, by + btn_h), updater.with_alpha(hover and primary or btn_border, (hover and (primary.a or 220) or (btn_border.a or 165)) * a), 8, Enum.DrawFlags.None, 1)
	local cls = L("bex_upd_panel_close")
	local cls_ts = Render.TextSize(updater.title_font, 13, cls)
	Render.Text(updater.title_font, 13, cls, Vec2(math.floor(bx + (btn_w - cls_ts.x) * 0.5), math.floor(by + (btn_h - cls_ts.y) * 0.5)), updater.with_alpha(text_c, (text_c.a or 255) * a))
end

function updater.handle_key(data)
	if not updater.panel_open then return true end
	if data.event ~= Enum.EKeyEvent.EKeyEvent_KEY_DOWN then return true end
	if data.key == Enum.ButtonCode.KEY_ESCAPE then
		updater.panel_open = false
		return false
	end
	if data.key == Enum.ButtonCode.KEY_LEFT then
		local hist = updater.active_history()
		if updater.history_index < #hist then
			updater.history_index = updater.history_index + 1
		end
		return false
	end
	if data.key == Enum.ButtonCode.KEY_RIGHT then
		if updater.history_index > 1 then
			updater.history_index = updater.history_index - 1
		end
		return false
	end
	if data.key == Enum.ButtonCode.KEY_MOUSE1 then
		local cx, cy = Input.GetCursorPos()
		if updater.close_rect and point_in_rect(cx, cy, updater.close_rect) then
			updater.panel_open = false
			return false
		end
		if updater.prev_rect and point_in_rect(cx, cy, updater.prev_rect) then
			local hist = updater.active_history()
			if updater.history_index < #hist then
				updater.history_index = updater.history_index + 1
			end
			return false
		end
		if updater.next_rect and point_in_rect(cx, cy, updater.next_rect) then
			if updater.history_index > 1 then
				updater.history_index = updater.history_index - 1
			end
			return false
		end
		if updater.panel_rect and point_in_rect(cx, cy, updater.panel_rect) then
			return false
		end
	end
	return true
end

ui._on_check_update = updater.check
ui._on_apply_update = updater.apply
ui._on_toggle_panel = updater.toggle_panel
updater.refresh_labels()

local function on_language_changed()
	refresh_bind_name()
	updater.refresh_labels()
end

qLocalization.SetOnChange(on_language_changed)

local script = {}

function script.OnUpdateEx()
	if not updater.checked and ui.upd_auto_check:Get() then
		updater.check()
	end
end

function script.OnUpdate()
	local me = Heroes.GetLocal()
	if not is_bex_hero(me) then
		if state.hero then clear_match() end
		return
	end

	if me ~= state.hero then
		clear_match()
		state.hero = me
		log("active on " .. HERO_NAME)
	end

	update_bind_island(ui.enabled:Get())
	if not ui.enabled:Get() then
		state.target = nil
		destroy_target_particle()
		return
	end

	if not ui.combo_key:IsDown() or Input.IsInputCaptured() or not Entity.IsAlive(me) then
		state.target = nil
		return
	end

	local prev = state.target
	state.target = select_target(me)
	if state.target ~= prev and state.target then
		log("target: " .. NPC.GetUnitName(state.target))
	end

	run_combo(me, state.target, GameRules.GetGameTime())
end

function script.OnProjectile(data)
	if not data or not state.hero or data.source ~= state.hero then return end
	local is_bex_atk = data.isAttack
		or (data.name and data.name:find("bex_attack", 1, true) ~= nil)
		or (data.fullName and data.fullName:find("bex_attack", 1, true) ~= nil)
	if is_bex_atk then
		combat.await_attack_until = 0
		combat.next_move = 0
	end
end

function script.OnKeyEvent(data)
	if not updater.handle_key(data) then return false end
	return handle_indicator_key(data)
end

function script.OnFrame()
	updater.draw_panel()
end

function script.OnDraw()
	if not is_bex_hero(state.hero) then return end
	draw_indicators(state.hero)
end

function script.OnGameEnd()
	clear_match()
end

return script
