-- OKAZAKI / DANCE Complete Client Bridge (client.lua)
local menuOpen = false
local reviveMode = 'Native'
local selectedPlayer = nil
local lastSafeCoords = nil
local duiObj = nil

local State = {
    godmode = false,
    godmode2 = false,
    superGodmode = false,
    superPunch = false,
    infiniteStamina = false,
    noRagdoll = false,
    soloSession = false,
    antiGodmode = false,
    antiAim = false,
    killAntiAim = false,
    passiveMode = false,
    killPassiveMode = false,
    antiBring = false,
    antiSpectate = false,
    v12Engine = false,
    turbo = false,
    nitro = false,
    txGodmode = false,
    txNoclip = false,
    trollSpectate = false,
    trollBugPlayer = false,
    trollLoopPlayer = false
}

local function notify(msg)
    BeginTextCommandThefeedPost('STRING')
    AddTextComponentSubstringPlayerName(tostring(msg or ''))
    EndTextCommandThefeedPostTicker(false, true)
    SendNUIMessage({ action = 'toast', text = tostring(msg or '') })
end

local function SendArrowToDui(dir)
    if not duiObj then return end
    local msg = string.format('{"action":"nav","direction":"%s"}', dir)
    if type(SendDuiMessage) == "function" then
        pcall(SendDuiMessage, duiObj, msg)
    end
end

local function syncPlayers()
    local list = {}
    for _, idx in ipairs(GetActivePlayers()) do
        local sid = GetPlayerServerId(idx)
        list[#list + 1] = {
            id = sid,
            name = GetPlayerName(idx) or ('Player ' .. tostring(sid))
        }
    end
    table.sort(list, function(a, b) return a.id < b.id end)
    SendNUIMessage({ action = 'updatePlayers', players = list })
end

local function setMenuVisible(open)
    menuOpen = open and true or false
    SetNuiFocus(menuOpen, menuOpen)
    SetNuiFocusKeepInput(false)
    SendNUIMessage({ action = 'setMenu', open = menuOpen })
    if menuOpen then
        syncPlayers()
    end
end

local function resolveTargetPed(serverId)
    if not serverId then return nil end
    local pIdx = GetPlayerFromServerId(tonumber(serverId))
    if pIdx and pIdx ~= -1 then
        local ped = GetPlayerPed(pIdx)
        if ped and ped ~= 0 and DoesEntityExist(ped) then
            return ped
        end
    end
    return nil
end

local function healPed(ped)
    if not ped or ped == 0 or not DoesEntityExist(ped) then return end
    local maxHp = GetEntityMaxHealth(ped)
    if not maxHp or maxHp < 100 then maxHp = 200 end
    SetEntityHealth(ped, maxHp)
    ClearPedBloodDamage(ped)
    ResetPedVisibleDamage(ped)
    ClearPedWetness(ped)
end

local function revivePed(ped, mode)
    if not ped or ped == 0 or not DoesEntityExist(ped) then return end
    local c = GetEntityCoords(ped)
    local h = GetEntityHeading(ped)
    NetworkResurrectLocalPlayer(c.x, c.y, c.z, h, true, false)
    local newPed = PlayerPedId()
    SetEntityCoordsNoOffset(newPed, c.x, c.y, c.z, false, false, false)
    ClearPedTasksImmediately(newPed)
    healPed(newPed)
    if mode == 'Script' then
        TriggerEvent('esx_ambulancejob:revive')
        TriggerEvent('hospital:client:Revive')
        TriggerEvent('qb-ambulancejob:client:revive')
    end
end

local function repairVehicle(fullRepair)
    local ped = PlayerPedId()
    local veh = GetVehiclePedIsIn(ped, false)
    if not veh or veh == 0 or not DoesEntityExist(veh) then
        notify('Wala ka sa loob ng sasakyan.')
        return
    end
    SetVehicleFixed(veh)
    SetVehicleDeformationFixed(veh)
    SetVehicleUndriveable(veh, false)
    if fullRepair then
        SetVehicleEngineHealth(veh, 1000.0)
        SetVehicleBodyHealth(veh, 1000.0)
        SetVehiclePetrolTankHealth(veh, 1000.0)
        SetVehicleDirtLevel(veh, 0.0)
        for wheel = 0, 7 do SetVehicleTyreFixed(veh, wheel) end
    end
    notify(fullRepair and 'Full Repair applied' or 'Vehicle Repair applied')
end

local function applyFullCosmic()
    local ped = PlayerPedId()
    local veh = GetVehiclePedIsIn(ped, false)
    if not veh or veh == 0 or not DoesEntityExist(veh) then
        notify('Wala ka sa loob ng sasakyan.')
        return
    end
    SetVehicleModKit(veh, 0)
    ToggleVehicleMod(veh, 18, true)
    ToggleVehicleMod(veh, 22, true)
    SetVehicleWindowTint(veh, 1)
    for modType = 0, 48 do
        local count = GetNumVehicleMods(veh, modType)
        if count and count > 0 then
            SetVehicleMod(veh, modType, count - 1, false)
        end
    end
    SetVehicleFixed(veh)
    SetVehicleDeformationFixed(veh)
    notify('FullCosmic applied')
end

local function triggerNitroBurst()
    local ped = PlayerPedId()
    local veh = GetVehiclePedIsIn(ped, false)
    if not veh or veh == 0 or not DoesEntityExist(veh) then
        notify('Wala ka sa loob ng sasakyan.')
        return
    end
    SetVehicleEnginePowerMultiplier(veh, 42.0)
    SetVehicleForwardSpeed(veh, GetEntitySpeed(veh) + 22.0)
    notify('Nitro Burst!')
    CreateThread(function()
        Wait(1200)
        if DoesEntityExist(veh) then
            SetVehicleEnginePowerMultiplier(veh, State.v12Engine and 28.0 or 1.0)
        end
    end)
end

local function teleportToWaypoint()
    local blip = GetFirstBlipInfoId(8)
    if not blip or blip == 0 or not DoesBlipExist(blip) then
        notify('Walang naka-set na Waypoint.')
        return
    end
    local c = GetBlipInfoIdCoord(blip)
    local found, groundZ = false, 0.0
    for z = 0.0, 1000.0, 25.0 do
        found, groundZ = GetGroundZFor_3dCoord(c.x, c.y, z, false)
        if found then break end
    end
    local destZ = found and (groundZ + 1.0) or 120.0
    local ped = PlayerPedId()
    local veh = GetVehiclePedIsIn(ped, false)
    local target = (veh and veh ~= 0 and DoesEntityExist(veh)) and veh or ped
    SetEntityCoordsNoOffset(target, c.x, c.y, destZ, false, false, false)
    lastSafeCoords = { x = c.x, y = c.y, z = destZ }
    notify('Teleported to Waypoint')
end

RegisterCommand('dancemenu', function()
    setMenuVisible(not menuOpen)
end, false)

RegisterKeyMapping('dancemenu', 'Toggle Knoxx Dance NUI', 'keyboard', 'F9')

RegisterNUICallback('setFocusState', function(data, cb)
    if data and data.open ~= nil then
        menuOpen = data.open and true or false
        SetNuiFocus(menuOpen, menuOpen)
    end
    cb({ ok = true })
end)

RegisterNUICallback('setReviveMode', function(data, cb)
    if data and (data.mode == 'Native' or data.mode == 'Script') then
        reviveMode = data.mode
        notify('Revive Mode: ' .. reviveMode)
    end
    cb({ ok = true })
end)

RegisterNUICallback('selectPlayer', function(data, cb)
    selectedPlayer = data
    cb({ ok = true })
end)

RegisterNUICallback('unselectPlayer', function(_, cb)
    selectedPlayer = nil
    State.trollSpectate = false
    State.trollBugPlayer = false
    State.trollLoopPlayer = false
    NetworkSetInSpectatorMode(false, PlayerPedId())
    cb({ ok = true })
end)

RegisterNUICallback('toggleFeature', function(data, cb)
    if not data or not data.key then cb({ ok = false }); return end
    local key = data.key
    local val = data.enabled and true or false
    State[key] = val

    local ped = PlayerPedId()
    local pid = PlayerId()
    local veh = GetVehiclePedIsIn(ped, false)

    if key == 'godmode' then
        SetEntityInvincible(ped, val or State.godmode2 or State.superGodmode or State.txGodmode)
    elseif key == 'godmode2' then
        SetEntityProofs(ped, val, val, val, val, val, val, val, val)
    elseif key == 'superGodmode' then
        SetEntityInvincible(ped, val)
        SetPlayerInvincible(pid, val)
    elseif key == 'noRagdoll' then
        SetPedCanRagdoll(ped, not val)
    elseif key == 'soloSession' then
        if val then NetworkStartSoloTutorialSession() else NetworkEndTutorialSession() end
    elseif key == 'passiveMode' then
        SetLocalPlayerAsGhost(val)
    elseif key == 'antiBring' then
        lastSafeCoords = GetEntityCoords(ped)
    elseif key == 'antiSpectate' then
        if val then NetworkSetInSpectatorMode(false, ped) end
    elseif key == 'v12Engine' then
        if veh and veh ~= 0 and DoesEntityExist(veh) then
            SetVehicleEnginePowerMultiplier(veh, val and 28.0 or 1.0)
        end
    elseif key == 'turbo' then
        if veh and veh ~= 0 and DoesEntityExist(veh) then
            SetVehicleModKit(veh, 0)
            ToggleVehicleMod(veh, 18, val)
        end
    elseif key == 'txGodmode' then
        SetEntityInvincible(ped, val or State.godmode or State.superGodmode)
    elseif key == 'txNoclip' then
        SetEntityCollision(ped, not val, not val)
        FreezeEntityPosition(ped, val)
        if not val then lastSafeCoords = GetEntityCoords(ped) end
    elseif key == 'trollSpectate' and data.targetPlayer then
        local tPed = resolveTargetPed(data.targetPlayer.id)
        if val and tPed then
            NetworkSetInSpectatorMode(true, tPed)
        else
            NetworkSetInSpectatorMode(false, ped)
        end
    end

    cb({ ok = true })
end)

RegisterNUICallback('runAction', function(data, cb)
    if not data or not data.action then cb({ ok = false }); return end
    local action = data.action
    local ped = PlayerPedId()
    local veh = GetVehiclePedIsIn(ped, false)

    if action == 'heal' or action == 'txHeal' then
        healPed(ped)
        notify('Healed')
    elseif action == 'revive' then
        revivePed(ped, data.mode or reviveMode)
        notify('Revived (' .. tostring(data.mode or reviveMode) .. ')')
    elseif action == 'vehRepair' then
        repairVehicle(false)
    elseif action == 'vehFullRepair' or action == 'txRepair' then
        repairVehicle(true)
    elseif action == 'vehFullCosmic' then
        applyFullCosmic()
    elseif action == 'vehNitroBurst' then
        triggerNitroBurst()
    elseif action == 'vehTire' then
        if veh and veh ~= 0 and DoesEntityExist(veh) then
            for wheel = 0, 7 do SetVehicleTyreFixed(veh, wheel) end
            notify('Tires fixed')
        else
            notify('Wala ka sa loob ng sasakyan.')
        end
    elseif action == 'vehDestroy' then
        if veh and veh ~= 0 and DoesEntityExist(veh) then
            NetworkExplodeVehicle(veh, true, false, false)
            notify('Vehicle destroyed')
        else
            notify('Wala ka sa loob ng sasakyan.')
        end
    elseif action == 'txTpWaypoint' then
        teleportToWaypoint()
    elseif data.targetPlayer then
        local tPed = resolveTargetPed(data.targetPlayer.id)
        if not tPed then
            notify('Hindi mahanap ang target player.')
            cb({ ok = false })
            return
        end
        local tc = GetEntityCoords(tPed)
        if action == 'trollBring' then
            local mc = GetEntityCoords(ped)
            SetEntityCoordsNoOffset(tPed, mc.x + 1.5, mc.y, mc.z, false, false, false)
        elseif action == 'trollDeleteVeh' then
            local tVeh = GetVehiclePedIsIn(tPed, false)
            if tVeh and tVeh ~= 0 and DoesEntityExist(tVeh) then DeleteEntity(tVeh) end
        elseif action == 'trollKill' then
            SetEntityHealth(tPed, 0)
        elseif action == 'trollLunch' then
            ApplyForceToEntity(tPed, 1, 0.0, 0.0, 48.0, 0.0, 0.0, 0.0, 0, true, true, true, false, true)
        elseif action == 'trollKickVeh' then
            ClearPedTasksImmediately(tPed)
        elseif action == 'trollSpawnVeh' then
            local model = GetHashKey('adder')
            RequestModel(model)
            while not HasModelLoaded(model) do Wait(10) end
            local sVeh = CreateVehicle(model, tc.x + 2.0, tc.y, tc.z, 0.0, true, false)
            if sVeh and DoesEntityExist(sVeh) then SetVehicleOnGroundProperly(sVeh) end
            SetModelAsNoLongerNeeded(model)
        elseif action == 'trollExplode' then
            AddExplosion(tc.x, tc.y, tc.z, 2, 1.0, true, false, 1.0)
        end
        notify(tostring(data.label or action) .. ' -> ' .. tostring(data.targetPlayer.name))
    end

    cb({ ok = true })
end)

RegisterNUICallback('tintChanged', function(data, cb)
    cb({ ok = true })
end)

CreateThread(function()
    while true do
        local waitMs = 400
        local ped = PlayerPedId()
        local pid = PlayerId()

        if menuOpen then
            waitMs = 0
            if IsControlJustPressed(0, 172) or IsDisabledControlJustPressed(0, 172) then
                SendArrowToDui("up")
            elseif IsControlJustPressed(0, 173) or IsDisabledControlJustPressed(0, 173) then
                SendArrowToDui("down")
            elseif IsControlJustPressed(0, 174) or IsDisabledControlJustPressed(0, 174) then
                SendArrowToDui("left")
            elseif IsControlJustPressed(0, 175) or IsDisabledControlJustPressed(0, 175) then
                SendArrowToDui("right")
            elseif IsControlJustPressed(0, 191) or IsDisabledControlJustPressed(0, 201) then
                SendArrowToDui("enter")
            end
        end

        if State.infiniteStamina then
            waitMs = 0
            RestorePlayerStamina(pid, 1.0)
        end

        if State.superPunch then
            waitMs = 0
            SetPlayerWeaponDamageModifier(pid, 10.0)
            SetPlayerMeleeWeaponDamageModifier(pid, 10.0)
        end

        if State.noRagdoll then
            waitMs = math.min(waitMs, 150)
            SetPedCanRagdoll(ped, false)
        end

        if State.antiBring and not State.txNoclip then
            local nowC = GetEntityCoords(ped)
            if lastSafeCoords then
                local dx = nowC.x - lastSafeCoords.x
                local dy = nowC.y - lastSafeCoords.y
                local dz = nowC.z - lastSafeCoords.z
                if math.sqrt(dx * dx + dy * dy + dz * dz) > 25.0 then
                    SetEntityCoordsNoOffset(ped, lastSafeCoords.x, lastSafeCoords.y, lastSafeCoords.z, false, false, false)
                else
                    lastSafeCoords = nowC
                end
            else
                lastSafeCoords = nowC
            end
        end

        if State.antiSpectate then
            waitMs = math.min(waitMs, 250)
            NetworkSetInSpectatorMode(false, ped)
        end

        if State.txNoclip then
            waitMs = 0
            local c = GetEntityCoords(ped)
            local h = GetEntityHeading(ped)
            local spd = IsControlPressed(0, 21) and 4.0 or 1.2
            local dx, dy, dz = 0.0, 0.0, 0.0
            local rad = math.rad(h)

            if IsControlPressed(0, 32) then
                dx = dx - math.sin(rad) * spd
                dy = dy + math.cos(rad) * spd
            end
            if IsControlPressed(0, 33) then
                dx = dx + math.sin(rad) * spd
                dy = dy - math.cos(rad) * spd
            end
            if IsControlPressed(0, 22) then
                dz = dz + spd * 0.6
            end
            if IsControlPressed(0, 36) then
                dz = dz - spd * 0.6
            end

            SetEntityCoordsNoOffset(ped, c.x + dx, c.y + dy, c.z + dz, false, false, false)
        end

        Wait(waitMs)
    end
end)