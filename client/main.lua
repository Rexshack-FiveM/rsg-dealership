local labels = LocaleTable()
local isOpen = false

CreateThread(function()
    for _, d in ipairs(Config.Dealerships) do
        local b = AddBlipForCoord(d.coords.x, d.coords.y, d.coords.z)
        SetBlipSprite(b, d.blip.sprite) SetBlipColour(b, d.blip.colour) SetBlipScale(b, d.blip.scale) SetBlipAsShortRange(b, true)
        BeginTextCommandSetBlipName('STRING') AddTextComponentSubstringPlayerName(L('blip_dealer')) EndTextCommandSetBlipName(b)
    end
end)

function DealerIsOpen() return isOpen end

-- Newer cars are missing in an older game: this player does not see them, so nobody buys a car their game cannot show.
local function known(res)
    if type(res) ~= 'table' or type(res.vehicles) ~= 'table' then return res end
    local list = {}
    for _, v in ipairs(res.vehicles) do if IsModelInCdimage(joaat(v.model)) then list[#list + 1] = v end end
    res.vehicles = list
    return res
end

local function close()
    if not isOpen then return end
    if StopPreview then StopPreview() end
    isOpen = false
    SetNuiFocusKeepInput(false)
    SetNuiFocus(false, false)
    SendNUIMessage({ action = 'hide' })
end

local function open()
    if isOpen then return end
    local res = known(Callback.await('state'))
    if not res or not res.ok then
        exports['rsg-core']:Notify(L(res and res.err or 'err_generic'), 'error')
        return
    end
    isOpen = true
    SetNuiFocus(true, true)
    SetNuiFocusKeepInput(true) -- keeps push-to-talk working
    SendNUIMessage({ action = 'show', labels = labels, data = res })
    CreateThread(function()
        while isOpen do
            DisableAllControlActions(0)
            EnableControlAction(0, 249, true)
            Wait(0)
        end
    end)
end

local zones = {}
local function useTarget() return Config.UseTarget and GetResourceState('rsg-target') == 'started' end

local function registerTargets()
    if not useTarget() then return end
    for _, id in ipairs(zones) do exports['rsg-target']:removeZone(id) end
    zones = {}
    for i, d in ipairs(Config.Dealerships) do
        zones[#zones + 1] = exports['rsg-target']:addSphereZone({
            coords = d.coords, radius = Config.TargetRadius, name = 'rsg-dealership:' .. i,
            options = { { name = 'dealer_open', label = L('target_open'), icon = 'fa-solid fa-car', distance = Config.InteractDistance + 1.0, onSelect = function() open() end } },
        })
    end
end
AddEventHandler('onClientResourceStart', function(res) if res == 'rsg-target' then registerTargets() end end)
CreateThread(function()
    local t = 0
    while GetResourceState('rsg-target') ~= 'started' and t < 100 do Wait(100) t = t + 1 end
    registerTargets()
end)

CreateThread(function()
    while true do
        local wait, ped = 1000, PlayerPedId()
        local pos = GetEntityCoords(ped)
        for _, d in ipairs(Config.Dealerships) do
            local dist = #(pos - d.coords)
            if dist < Config.MarkerDistance and not isOpen and not useTarget() then
                wait = 0
                local m = Config.Marker
                DrawMarker(m.type, d.coords.x, d.coords.y, d.coords.z, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, m.size, m.size, m.size, m.r, m.g, m.b, m.a, false, true, 2, false, nil, nil, false)
                if dist < Config.InteractDistance then
                    BeginTextCommandDisplayHelp('STRING') AddTextComponentSubstringPlayerName(L('prompt')) EndTextCommandDisplayHelp(0, false, true, -1)
                    if IsControlJustPressed(0, Config.OpenKey) and not IsPedInAnyVehicle(ped, false) then open() end
                end
            end
        end
        Wait(wait)
    end
end)

RegisterNUICallback('close', function(_, cb) close() cb('ok') end)
for _, name in ipairs({ 'state', 'buy', 'payNow', 'settle', 'collect', 'returnCar', 'admin', 'adminImport', 'adminFunds', 'repair' }) do
    RegisterNUICallback(name, function(d, cb)
        if not isOpen then return cb({ ok = false, err = 'err_generic' }) end
        d = type(d) == 'table' and d or {}
        local res
        if name == 'state' or name == 'admin' then res = Callback.await(name)
        elseif name == 'buy' then res = Callback.await(name, d.model, d.pct, d.term)
        elseif name == 'adminImport' then res = Callback.await(name, d.model, d.qty, d.minutes)
        elseif name == 'adminFunds' then res = Callback.await(name, d.delta)
        else res = Callback.await(name, d.id) end
        cb(known(res) or { ok = false, err = 'err_generic' })
    end)
end

AddEventHandler('onResourceStop', function(r) if r == GetCurrentResourceName() and isOpen then SetNuiFocusKeepInput(false) SetNuiFocus(false, false) end end)
