-- Lock key, engine key, status text and applying saved damage. Fuel is handled by rsg-fuel (state bag "fuel").
local F = Config.Fuel

local function owned(veh) return veh and veh ~= 0 and DoesEntityExist(veh) and Entity(veh).state.rsg_owner ~= nil end

local function fuelOf(veh) return tonumber(Entity(veh).state.fuel) or 50 end
exports('GetFuel', function(veh) return owned(veh) and fuelOf(veh) or nil end)
exports('SetFuel', function(veh, v) if owned(veh) and NetworkHasControlOfEntity(veh) then Entity(veh).state:set('fuel', math.max(0, math.min(100, tonumber(v) or 0)), true) end end)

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

-- True while another script's page has the mouse, so that typing there does not lock the car or stop the engine.
-- The vehicle panel of rsg-hud has buttons for both and is let through.
local function pageOpen()
    return IsNuiFocused() and not (GetResourceState('rsg-hud') == 'started' and exports['rsg-hud']:IsPanelOpen())
end

RegisterCommand('lock', function()
    if pageOpen() then return end
    local veh = closestOwned()
    if not veh or not NetworkGetEntityIsNetworked(veh) then return exports['rsg-core']:Notify(L('err_vehicle'), 'error') end
    local res = Callback.await('lock', NetworkGetNetworkIdFromEntity(veh))
    if not res or not res.ok then return exports['rsg-core']:Notify(L(res and res.err or 'err_generic'), 'error') end
    exports['rsg-core']:Notify({ description = L(res.locked and 'locked' or 'unlocked'), type = res.locked and 'success' or 'info', icon = 'lock' })
    PlaySoundFrontend(-1, res.locked and 'SELECT' or 'BACK', 'HUD_FRONTEND_DEFAULT_SOUNDSET', true)
    CreateThread(function()
        for _ = 1, 2 do SetVehicleLights(veh, 2) Wait(150) SetVehicleLights(veh, 0) Wait(150) end
    end)
end, false)
RegisterKeyMapping('lock', L('key_lock'), 'keyboard', Config.Lock.Key)

---------------------------------------------------------------- status text
-- Fuel use, the fuel gauge and pumps are done by rsg-fuel. Here only the lock and engine text.
local function text(x, y, s, scale)
    SetTextFont(4) SetTextScale(0.0, scale) SetTextColour(255, 255, 255, 215) SetTextOutline()
    BeginTextCommandDisplayText('STRING') AddTextComponentSubstringPlayerName(s) EndTextCommandDisplayText(x, y)
end

CreateThread(function()
    if not F.ShowGauge then return end
    while true do
        local wait, ped = 500, PlayerPedId()
        local veh = GetVehiclePedIsIn(ped, false)
        if owned(veh) and GetPedInVehicleSeat(veh, -1) == ped then
            wait = 0
            if Entity(veh).state.rsg_locked then text(0.865, 0.915, L('locked'), 0.32) end
            if not GetIsVehicleEngineRunning(veh) then text(0.865, 0.89, L('engine_off'), 0.32) end
        end
        Wait(wait)
    end
end)

---------------------------------------------------------------- engine key
local E = Config.Engine
local wanted = false

RegisterCommand('engine', function()
    if not E.Enabled or pageOpen() then return end
    local ped = PlayerPedId()
    local veh = GetVehiclePedIsIn(ped, false)
    if not owned(veh) or GetPedInVehicleSeat(veh, -1) ~= ped then return end
    if GetIsVehicleEngineRunning(veh) then
        wanted = false
        SetVehicleEngineOn(veh, false, true, true)
        return exports['rsg-core']:Notify({ description = L('engine_off'), type = 'warn', icon = 'car' })
    end
    if F.Enabled and fuelOf(veh) <= 0 then return exports['rsg-core']:Notify({ description = L('fuel_empty'), type = 'warn', icon = 'car' }) end
    if GetVehicleEngineHealth(veh) <= 0 then return exports['rsg-core']:Notify({ description = L('engine_broken'), type = 'error', icon = 'car' }) end
    wanted = true
    SetVehicleUndriveable(veh, false)
    SetVehicleEngineOn(veh, true, false, true)
    exports['rsg-core']:Notify({ description = L('engine_on'), type = 'info', icon = 'car' })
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
                if veh ~= prev then prev, wanted = veh, false end
                wait = wanted and 250 or 0 -- started on purpose: nothing to hold back
                if not wanted and GetIsVehicleEngineRunning(veh) then SetVehicleEngineOn(veh, false, true, true) end
            end
        elseif prev then
            if E.StopOnExit and DoesEntityExist(prev) and owned(prev) and GetPedInVehicleSeat(prev, -1) == 0 then SetVehicleEngineOn(prev, false, true, true) end
            prev, wanted = nil, false
        end
        Wait(wait)
    end
end)
