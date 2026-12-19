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
    local res = Callback.await('state')
    if not res or not res.ok then
        exports['rsg-core']:Notify(L(res and res.err or 'err_generic'))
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

CreateThread(function()
    while true do
        local wait, ped = 1000, PlayerPedId()
        local pos = GetEntityCoords(ped)
        for _, d in ipairs(Config.Dealerships) do
            local dist = #(pos - d.coords)
            if dist < Config.MarkerDistance and not isOpen then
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
        cb(res or { ok = false, err = 'err_generic' })
    end)
end

AddEventHandler('onResourceStop', function(r) if r == GetCurrentResourceName() and isOpen then SetNuiFocus(false, false) end end)
