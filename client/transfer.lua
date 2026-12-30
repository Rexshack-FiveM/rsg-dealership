-- Selling or giving a car to another player: the window of the seller, and the window of the player who is asked.
local C = Config.PlayerSales or { Enabled = false }
local GENERIC = { ok = false, err = 'err_generic' }
local page = nil  -- 'sell' or 'offer' while a window is open
local net = nil   -- network id of the car the seller has the window open for
local offer = nil -- what the server asks this player, or nil

local function notify(key, kind) exports['rsg-core']:Notify(L(key), kind) end

local function mine(veh)
    local owner = Entity(veh).state.rsg_owner
    if not owner then return false end
    local d = exports['rsg-core']:GetPlayerData()
    return d ~= nil and d.citizenid == owner
end

local function close()
    if not page then return end
    page = nil
    SetNuiFocusKeepInput(false)
    SetNuiFocus(false, false)
    SendNUIMessage({ action = 'closeSale' })
end

local function show(name, data)
    page = name
    SetNuiFocus(true, true)
    SetNuiFocusKeepInput(true) -- keeps push-to-talk working
    SendNUIMessage({ action = 'openSale', page = name, labels = LocaleTable(), data = data })
    CreateThread(function()
        while page == name do
            DisableAllControlActions(0)
            EnableControlAction(0, 249, true)
            if IsEntityDead(PlayerPedId()) then close() end
            Wait(0)
        end
    end)
end

local function free() return not page and not IsNuiFocused() and not IsPauseMenuActive() and not IsEntityDead(PlayerPedId()) end

local function sell(veh)
    if not free() or not DoesEntityExist(veh) or not NetworkGetEntityIsNetworked(veh) then return end
    CreateThread(function()
        local id = NetworkGetNetworkIdFromEntity(veh)
        local res = Callback.await('saleInfo', id) or GENERIC
        if not res.ok then return notify(res.err or 'err_generic', 'error') end
        if not free() then return end
        net = id
        show('sell', res)
    end)
end

---------------------------------------------------------------- the target on your own car, and the command
local function register()
    if not C.Enabled or not Config.UseTarget or GetResourceState('rsg-target') ~= 'started' then return end
    exports['rsg-target']:addGlobalVehicle({ { name = 'dealer_sell', label = L('target_sell'), icon = 'fa-solid fa-handshake', distance = 3.0,
        canInteract = function(ent) return not page and mine(ent) end, onSelect = function(d) sell(d.entity) end } })
end
AddEventHandler('onClientResourceStart', function(res)
    if res == 'rsg-target' or res == GetCurrentResourceName() then register() end
end)

if C.Enabled and C.Command then
    RegisterCommand(C.Command, function()
        local pos, best, gap = GetEntityCoords(PlayerPedId()), nil, C.Distance
        for _, veh in ipairs(GetGamePool('CVehicle')) do
            local d = #(GetEntityCoords(veh) - pos)
            if d <= gap and mine(veh) then best, gap = veh, d end
        end
        if not best then return notify('err_sale_none', 'error') end
        sell(best)
    end, false)
end

---------------------------------------------------------------- being asked
-- The window waits until no other page is open. nil: the question is gone.
RegisterNetEvent('rsg-dealership:client:saleOffer', function(new)
    offer = new
    if not new then
        if page == 'offer' then close() end
        return
    end
    CreateThread(function()
        while offer == new and not free() do Wait(250) end
        if offer == new then show('offer', new) end
    end)
end)

---------------------------------------------------------------- the page
RegisterNUICallback('saleClose', function(_, cb)
    cb({ ok = true })
    local o = page == 'offer' and offer
    close()
    if o then -- closing the window is a no
        offer = nil
        Callback.await('saleAnswer', o.id, false)
    end
end)
-- While a text box has the cursor the game gets no keys.
RegisterNUICallback('saleTyping', function(data, cb)
    cb({})
    if page then SetNuiFocusKeepInput(not (type(data) == 'table' and data.on == true)) end
end)
RegisterNUICallback('saleInfo', function(_, cb)
    if page ~= 'sell' then return cb(GENERIC) end
    cb(Callback.await('saleInfo', net) or GENERIC)
end)
RegisterNUICallback('saleOffer', function(data, cb)
    if page ~= 'sell' or type(data) ~= 'table' then return cb(GENERIC) end
    local res = Callback.await('saleOffer', net, math.tointeger(data.buyer), math.tointeger(data.price)) or GENERIC
    cb(res)
    if not res.ok then return end
    close()
    notify('sale_asked', 'info')
end)
RegisterNUICallback('saleAnswer', function(data, cb)
    if page ~= 'offer' or not offer or type(data) ~= 'table' then return cb(GENERIC) end
    local o = offer
    local res = Callback.await('saleAnswer', o.id, data.account) or GENERIC
    cb(res)
    -- Short of money or a step too far away: the offer still stands and the window stays open.
    if not res.ok and (res.err == 'err_funds' or res.err == 'err_near_car' or res.err == 'err_dead') then return end
    if offer == o then offer = nil end
    close()
    if not res.ok then notify(res.err or 'err_generic', 'error') end
end)

AddEventHandler('onResourceStop', function(res)
    if res == GetCurrentResourceName() and page then
        SetNuiFocusKeepInput(false)
        SetNuiFocus(false, false)
    end
end)
