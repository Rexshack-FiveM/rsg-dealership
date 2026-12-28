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

-- The salesperson of every dealership. Only this player's game has them; the server checks the position of the player.
local sellers = {} -- [dealership index] = { ped, zone, target }
local function useTarget() return Config.UseTarget and GetResourceState('rsg-target') == 'started' end

local function options()
    return { {
        name = 'dealer_open', label = L('target_open'), icon = 'fa-solid fa-car', distance = Config.InteractDistance + 1.0,
        canInteract = function() return not isOpen end,
        onSelect = function() open() end,
    } }
end

local function loadModel(name)
    local model = joaat(name)
    if not IsModelInCdimage(model) then return end
    RequestModel(model)
    local till = GetGameTimer() + 5000
    while not HasModelLoaded(model) and GetGameTimer() < till do Wait(20) end
    return HasModelLoaded(model) and model or nil
end

-- The height of the floor. coords is where a player stands, about one metre above it.
local function floorAt(at)
    local till = GetGameTimer() + 2000
    repeat
        RequestCollisionAtCoord(at.x, at.y, at.z)
        local ok, z = GetGroundZFor_3dCoord(at.x, at.y, at.z + 0.5, false)
        if ok and math.abs(z - at.z) < 1.5 then return z end
        Wait(100)
    until GetGameTimer() > till
    return at.z - 1.0
end

local function makeSeller(d)
    local model = Config.Npc and loadModel(d.npc or Config.Npc.Model)
    if not model then return end
    local at = d.coords
    local ped = CreatePed(4, model, at.x, at.y, floorAt(at), d.heading or 0.0, false, false)
    SetModelAsNoLongerNeeded(model)
    if ped == 0 then return end
    SetEntityAsMissionEntity(ped, true, true)
    SetPedDefaultComponentVariation(ped)
    SetBlockingOfNonTemporaryEvents(ped, true)
    SetEntityInvincible(ped, true)
    SetPedCanRagdoll(ped, false)
    FreezeEntityPosition(ped, true)
    if Config.Npc.Scenario then TaskStartScenarioInPlace(ped, Config.Npc.Scenario, 0, true) end
    return ped
end

local function removeSeller(i)
    local s = sellers[i]
    if not s then return end
    local target = GetResourceState('rsg-target') == 'started'
    if s.zone and target then exports['rsg-target']:removeZone(s.zone) end
    if s.ped and s.target and target then exports['rsg-target']:removeLocalEntity(s.ped, { 'dealer_open' }) end
    if s.ped and DoesEntityExist(s.ped) then DeleteEntity(s.ped) end
    sellers[i] = nil
end

-- Makes what is missing: the salesperson, and the target on them. Without one (switched off, or no model) the spot itself is the target.
local function keepSeller(i, d)
    local s = sellers[i]
    if s and s.ped and not DoesEntityExist(s.ped) then removeSeller(i) s = nil end
    if not s then
        s = { ped = makeSeller(d) }
        sellers[i] = s
    end
    if not useTarget() then return end
    if s.ped and not s.target then
        s.target = true
        exports['rsg-target']:addLocalEntity(s.ped, options())
    elseif not s.ped and not s.zone then
        s.zone = exports['rsg-target']:addSphereZone({ coords = d.coords, radius = Config.TargetRadius, name = 'rsg-dealership:' .. i, options = options() })
    end
end

-- A restarted rsg-target has forgotten everything; the loop below adds it again.
AddEventHandler('onClientResourceStart', function(res)
    if res == 'rsg-target' then for _, s in pairs(sellers) do s.zone, s.target = nil, nil end end
end)

CreateThread(function()
    local range = Config.Npc and Config.Npc.Range or 50.0
    while true do
        local pos = GetEntityCoords(PlayerPedId())
        for i, d in ipairs(Config.Dealerships) do
            local gap = #(pos - d.coords)
            if gap < range then keepSeller(i, d) elseif gap > range + 20.0 then removeSeller(i) end
        end
        Wait(1000)
    end
end)

-- Without rsg-target: the E key next to the salesperson, or at the marker when there is no salesperson.
CreateThread(function()
    while true do
        local wait, ped = 1000, PlayerPedId()
        if not isOpen and not useTarget() then
            local pos = GetEntityCoords(ped)
            for i, d in ipairs(Config.Dealerships) do
                local dist = #(pos - d.coords)
                if dist < Config.MarkerDistance then
                    wait = 0
                    if not (sellers[i] and sellers[i].ped) then
                        local m = Config.Marker
                        DrawMarker(m.type, d.coords.x, d.coords.y, d.coords.z, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, m.size, m.size, m.size, m.r, m.g, m.b, m.a, false, true, 2, false, nil, nil, false)
                    end
                    if dist < Config.InteractDistance then
                        BeginTextCommandDisplayHelp('STRING') AddTextComponentSubstringPlayerName(L('prompt')) EndTextCommandDisplayHelp(0, false, true, -1)
                        if IsControlJustPressed(0, Config.OpenKey) and not IsPedInAnyVehicle(ped, false) then open() end
                    end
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

AddEventHandler('onResourceStop', function(r)
    if r ~= GetCurrentResourceName() then return end
    if isOpen then SetNuiFocusKeepInput(false) SetNuiFocus(false, false) end
    for i in pairs(sellers) do removeSeller(i) end
end)
