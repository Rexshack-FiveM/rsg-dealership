-- Lock key, fuel use and gauge, petrol stations and applying saved damage.
local F = Config.Fuel
local round1 = function(n) return math.floor(n * 10 + 0.5) / 10 end

local function owned(veh) return veh and veh ~= 0 and DoesEntityExist(veh) and Entity(veh).state.rsg_owner ~= nil end

local function fuelOf(veh) return tonumber(Entity(veh).state.rsg_fuel) or 50 end
exports('GetFuel', function(veh) return owned(veh) and fuelOf(veh) or nil end)
exports('SetFuel', function(veh, v) if owned(veh) and NetworkHasControlOfEntity(veh) then Entity(veh).state:set('rsg_fuel', math.max(0, math.min(100, tonumber(v) or 0)), true) end end)

---------------------------------------------------------------- saved damage
RegisterNetEvent('rsg-dealership:client:apply', function(netId, engine, body, tank)
    local veh, tries = 0, 0
    while tries < 100 do
        if NetworkDoesNetworkIdExist(netId) then
            veh = NetworkGetEntityFromNetworkId(netId)
            if veh ~= 0 and DoesEntityExist(veh) then break end
        end
        Wait(100) tries = tries + 1
    end
    if veh == 0 or not DoesEntityExist(veh) then return end
    local t = 0
    while not NetworkHasControlOfEntity(veh) and t < 30 do NetworkRequestControlOfEntity(veh) Wait(100) t = t + 1 end
    SetVehicleEngineHealth(veh, engine + 0.0)
    SetVehicleBodyHealth(veh, body + 0.0)
    SetVehiclePetrolTankHealth(veh, tank + 0.0)
end)

---------------------------------------------------------------- locking
local function closestOwned()
    local ped = PlayerPedId()
    local inside = GetVehiclePedIsIn(ped, false)
    if owned(inside) then return inside end
    local pos, best, bestD = GetEntityCoords(ped), nil, Config.Lock.Distance
    for _, v in ipairs(GetGamePool('CVehicle')) do
        if owned(v) then
            local d = #(GetEntityCoords(v) - pos)
            if d < bestD then best, bestD = v, d end
        end
    end
    return best
end

RegisterCommand('lock', function()
    local veh = closestOwned()
    if not veh or not NetworkGetEntityIsNetworked(veh) then return exports['rsg-core']:Notify(L('err_vehicle')) end
    local res = Callback.await('lock', NetworkGetNetworkIdFromEntity(veh))
    if not res or not res.ok then return exports['rsg-core']:Notify(L(res and res.err or 'err_generic')) end
    exports['rsg-core']:Notify(L(res.locked and 'locked' or 'unlocked'))
    PlaySoundFrontend(-1, res.locked and 'SELECT' or 'BACK', 'HUD_FRONTEND_DEFAULT_SOUNDSET', true)
    CreateThread(function()
        for _ = 1, 2 do SetVehicleLights(veh, 2) Wait(150) SetVehicleLights(veh, 0) Wait(150) end
    end)
end, false)
RegisterKeyMapping('lock', L('key_lock'), 'keyboard', Config.Lock.Key)

---------------------------------------------------------------- fuel use and gauge
local function text(x, y, s, scale)
    SetTextFont(4) SetTextScale(0.0, scale) SetTextColour(255, 255, 255, 215) SetTextOutline()
    BeginTextCommandDisplayText('STRING') AddTextComponentSubstringPlayerName(s) EndTextCommandDisplayText(x, y)
end

CreateThread(function()
    if not F.Enabled then return end
    local warned = false
    while true do
        Wait(1000)
        local ped = PlayerPedId()
        local veh = GetVehiclePedIsIn(ped, false)
        if owned(veh) and GetPedInVehicleSeat(veh, -1) == ped and NetworkHasControlOfEntity(veh) then
            local fuel = fuelOf(veh)
            if GetIsVehicleEngineRunning(veh) and fuel > 0 then
                fuel = math.max(0, fuel - (F.Idle + GetEntitySpeed(veh) * F.PerSpeed))
                Entity(veh).state:set('rsg_fuel', round1(fuel), true)
            end
            if fuel < F.LowWarning and fuel > 0 and not warned then warned = true exports['rsg-core']:Notify(L('fuel_low')) end
            if fuel >= F.LowWarning then warned = false end
        end
    end
end)

CreateThread(function()
    if not F.Enabled then return end
    while true do
        local wait, ped = 500, PlayerPedId()
        local veh = GetVehiclePedIsIn(ped, false)
        if owned(veh) and GetPedInVehicleSeat(veh, -1) == ped then
            wait = 0
            local fuel = fuelOf(veh)
            if fuel <= 0 then
                SetVehicleEngineOn(veh, false, true, true)
                SetVehicleUndriveable(veh, true)
            elseif not IsVehicleDriveable(veh, false) and GetVehicleEngineHealth(veh) > 0 then
                SetVehicleUndriveable(veh, false)
            end
            if F.ShowGauge then
                text(0.865, 0.94, L('fuel_label') .. ' ' .. math.floor(fuel + 0.5) .. '%', 0.4)
                if Entity(veh).state.rsg_locked then text(0.865, 0.915, L('locked'), 0.32) end
                if not GetIsVehicleEngineRunning(veh) then text(0.865, 0.89, L('engine_off'), 0.32) end
            end
        end
        Wait(wait)
    end
end)

---------------------------------------------------------------- petrol stations
CreateThread(function()
    if not F.Enabled then return end
    for _, s in ipairs(F.Stations) do
        local b = AddBlipForCoord(s.x, s.y, s.z)
        SetBlipSprite(b, F.Blip.sprite) SetBlipColour(b, F.Blip.colour) SetBlipScale(b, F.Blip.scale) SetBlipAsShortRange(b, true)
        BeginTextCommandSetBlipName('STRING') AddTextComponentSubstringPlayerName(L('blip_fuel')) EndTextCommandSetBlipName(b)
    end
    local last = 0
    while true do
        local wait, ped = 800, PlayerPedId()
        local veh = GetVehiclePedIsIn(ped, false)
        if owned(veh) and GetPedInVehicleSeat(veh, -1) == ped and NetworkGetEntityIsNetworked(veh) then
            local pos = GetEntityCoords(veh)
            for _, s in ipairs(F.Stations) do
                if #(pos - s) <= F.Radius then
                    wait = 0
                    if GetEntitySpeed(veh) < 1.0 and fuelOf(veh) < 99.9 then
                        BeginTextCommandDisplayHelp('STRING') AddTextComponentSubstringPlayerName(L('fuel_prompt')) EndTextCommandDisplayHelp(0, false, true, -1)
                        if IsControlPressed(0, 38) and GetGameTimer() - last >= 1000 then
                            last = GetGameTimer()
                            local res = Callback.await('refuel', NetworkGetNetworkIdFromEntity(veh))
                            if res and res.ok then
                                if res.full then exports['rsg-core']:Notify(L('fuel_full')) end
                            elseif res then
                                exports['rsg-core']:Notify(L(res.err or 'err_generic'))
                                last = GetGameTimer() + 3000
                            end
                        end
                    end
                    break
                end
            end
        end
        Wait(wait)
    end
end)

---------------------------------------------------------------- engine key
local E = Config.Engine
local wanted = false

RegisterCommand('engine', function()
    if not E.Enabled then return end
    local ped = PlayerPedId()
    local veh = GetVehiclePedIsIn(ped, false)
    if not owned(veh) or GetPedInVehicleSeat(veh, -1) ~= ped then return end
    if GetIsVehicleEngineRunning(veh) then
        wanted = false
        SetVehicleEngineOn(veh, false, true, true)
        return exports['rsg-core']:Notify(L('engine_off'))
    end
    if F.Enabled and fuelOf(veh) <= 0 then return exports['rsg-core']:Notify(L('fuel_empty')) end
    if GetVehicleEngineHealth(veh) <= 0 then return exports['rsg-core']:Notify(L('engine_broken')) end
    wanted = true
    SetVehicleUndriveable(veh, false)
    SetVehicleEngineOn(veh, true, false, true)
    exports['rsg-core']:Notify(L('engine_on'))
end, false)
RegisterKeyMapping('engine', L('key_engine'), 'keyboard', E.Key)

-- Stops the game starting the engine by itself when you get into one of your cars.
CreateThread(function()
    if not E.Enabled or E.AutoStart then return end
    local prev
    while true do
        local wait, ped = 300, PlayerPedId()
        local veh = GetVehiclePedIsIn(ped, false)
        if veh == 0 then veh = GetVehiclePedIsTryingToEnter(ped) end
        if veh ~= 0 and owned(veh) then
            local drv = GetPedInVehicleSeat(veh, -1)
            if drv == 0 or drv == ped then
                wait = 0
                if veh ~= prev then prev, wanted = veh, false end
                if not wanted and GetIsVehicleEngineRunning(veh) then SetVehicleEngineOn(veh, false, true, true) end
            end
        elseif prev then
            if E.StopOnExit and DoesEntityExist(prev) and owned(prev) and GetPedInVehicleSeat(prev, -1) == 0 then SetVehicleEngineOn(prev, false, true, true) end
            prev, wanted = nil, false
        end
        Wait(wait)
    end
end)
