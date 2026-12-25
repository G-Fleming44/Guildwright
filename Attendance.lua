-- After a boss kill, offer the raid leader the boss award. Nothing is given without a click.
local _, ns = ...

local function whenCalm(fn)
	if InCombatLockdown() or C_ChatInfo.InChatMessagingLockdown() then
		C_Timer.After(2, function()
			whenCalm(fn)
		end)
	else
		fn()
	end
end

ns.RegisterEvent("ENCOUNTER_END", function(_, encounterName, _, _, success)
	if ns.IsSecret(success) or success ~= 1 then
		return
	end
	local boss = not ns.IsSecret(encounterName) and ns.CleanText(encounterName, 60) or "Boss"
	if not ns.guild or not ns.options.bossPrompt or not ns.UsesDKP() or not IsInRaid() or not UnitIsGroupLeader("player") then
		return
	end
	if not ns.IsOfficer() or (ns.Setting("boss") or 0) <= 0 then
		return
	end
	C_Timer.After(3, function()
		whenCalm(function()
			ns.Dialogs.Award({ target = "group", amount = ns.Setting("boss"), reason = boss .. " killed" })
		end)
	end)
end)
