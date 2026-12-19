-- Locks, fuel stations and saved damage for collected cars.
local core = exports['rsg-core']
local catalogue, fail = Dealer.catalogue, Dealer.fail
local spawned, owners = Dealer.spawned, Dealer.owners
local lastSaved, stamps = {}, {}

local function round1(n) return math.floor((tonumber(n) or 0) * 10 + 0.5) / 10 end
local function clamp(n, lo, hi) return math.max(lo, math.min(hi, n)) end

local function idOf(ent)
    for id, v in pairs(spawned) do if v == ent then return id end end
end

local function entityOf(netId)
    netId = math.tointeger(netId)
    if not netId then return nil end
    local ent = NetworkGetEntityFromNetworkId(netId)
    if ent and ent ~= 0 and DoesEntityExist(ent) then return ent end
end

local function near(src, ent, dist)
    local ped = GetPlayerPed(src)
    if not ped or ped == 0 then return false end
    return #(GetEntityCoords(ped) - GetEntityCoords(ent)) <= dist
end

local function cooldown(src, ms)
    local now = GetGameTimer()
    if stamps[src] and now - stamps[src] < ms then return false end
    stamps[src] = now
    return true
end

---------------------------------------------------------------- saved state
-- fuel, engine, body, tank for a collected car (nil when it no longer exists).
function Dealer.snapshot(id)
    local v = spawned[id]
    if not v or not DoesEntityExist(v) then return nil end
    local fuel = tonumber(Entity(v).state.rsg_fuel) or 50
    return round1(clamp(fuel, 0, 100)),
        round1(clamp(GetVehicleEngineHealth(v), Config.Damage.MinEngine, 1000)),
        round1(clamp(GetVehicleBodyHealth(v), 0, 1000)),
        round1(clamp(GetVehiclePetrolTankHealth(v), 0, 1000))
end

function Dealer.save(id, force)
    local fuel, e, b, t = Dealer.snapshot(id)
    if not fuel then return end
    local key = ('%s|%s|%s|%s'):format(fuel, e, b, t)
    if not force and lastSaved[id] == key then return end
    lastSaved[id] = key
    MySQL.update('UPDATE rsg_dealership_vehicles SET fuel = ?, engine = ?, body = ?, tank = ? WHERE id = ?', { fuel, e, b, t, id })
end

-- Called when a car is spawned: puts the saved fuel on it and has the owner's game apply the saved damage.
function Dealer.prepare(veh, r, src)
    local st = Entity(veh).state
    st:set('rsg_fuel', tonumber(r.fuel) or 50, true)
    st:set('rsg_locked', false, true)
    SetVehicleDoorsLocked(veh, 1)
    lastSaved[r.id] = nil
    TriggerClientEvent('rsg-dealership:client:apply', src, NetworkGetNetworkIdFromEntity(veh), tonumber(r.engine) or 1000, tonumber(r.body) or 1000, tonumber(r.tank) or 1000)
end

CreateThread(function()
    while true do
        Wait(math.max(5, Config.Damage.Interval) * 1000)
        for id in pairs(spawned) do
            local ok, err = pcall(Dealer.save, id, false)
            if not ok then print(('[rsg-dealership] save failed: %s'):format(tostring(err))) end
        end
    end
end)

AddEventHandler('onResourceStop', function(res)
    if res ~= GetCurrentResourceName() then return end
    for id in pairs(spawned) do pcall(Dealer.save, id, true) end
end)

---------------------------------------------------------------- locking
Callback.register('lock', function(src, netId)
    local d = core:GetPlayerData(src)
    if not d then return fail('err_generic') end
    if not cooldown(src, Config.Lock.Cooldown) then return fail('err_busy') end
    local ent = entityOf(netId)
    if not ent then return fail('err_vehicle') end
    local id = idOf(ent)
    if not id or owners[id] ~= d.citizenid then return fail('err_key') end
    if not near(src, ent, Config.Lock.Distance + 2.0) then return fail('err_near_car') end
    local lock = not Entity(ent).state.rsg_locked
    SetVehicleDoorsLocked(ent, lock and 2 or 1)
    Entity(ent).state:set('rsg_locked', lock, true)
    return { ok = true, locked = lock }
end)

-- For other scripts: does this player hold the key (own it) for the car with this plate?
exports('HasKey', function(src, plate)
    local d = core:GetPlayerData(tonumber(src))
    if not d or type(plate) ~= 'string' then return false end
    plate = plate:gsub('%s+$', '')
    for id, v in pairs(spawned) do
        if owners[id] == d.citizenid and DoesEntityExist(v) and (GetVehicleNumberPlateText(v) or ''):gsub('%s+$', '') == plate then return true end
    end
    return false
end)

---------------------------------------------------------------- fuel
Callback.register('refuel', function(src, netId)
    local F = Config.Fuel
    if not F.Enabled then return fail('err_generic') end
    local d = core:GetPlayerData(src)
    if not d then return fail('err_generic') end
    if not cooldown(src, 700) then return fail('err_busy') end
    local ent = entityOf(netId)
    local id = ent and idOf(ent)
    if not id then return fail('err_vehicle') end
    local ped = GetPlayerPed(src)
    local p = GetEntityCoords(ped)
    local atStation = false
    for _, s in ipairs(F.Stations) do
        if #(p - s) <= F.Radius + 3.0 then atStation = true break end
    end
    if not atStation or not near(src, ent, 10.0) then return fail('err_far') end
    local fuel = tonumber(Entity(ent).state.rsg_fuel) or 50
    local add = math.min(F.Step, 100 - fuel)
    if add < 0.1 then return { ok = true, fuel = fuel, full = true } end
    local cost = math.max(1, math.floor((tonumber(Economy.Price('service', math.ceil(add * F.PricePerUnit), 'fuel')) or math.ceil(add * F.PricePerUnit)) + 0.5))
    if not Dealer.takeMoney(src, cost, 'service:fuel', Config.PayDepositFrom) then return fail('err_funds') end
    Economy.Collect(cost, 'sales tax: fuel')
    fuel = round1(math.min(100, fuel + add))
    Entity(ent).state:set('rsg_fuel', fuel, true)
    return { ok = true, fuel = fuel, full = fuel >= 99.9 }
end)

---------------------------------------------------------------- repairs (at the dealership, car returned)
Callback.register('repair', function(src, id)
    local d, err = Dealer.ctx(src)
    if not d then return fail(err) end
    if not Dealer.dealerAt(src) then return fail('err_far') end
    if not cooldown(src, Config.Cooldown) then return fail('err_busy') end
    local r = Dealer.row(src, id)
    local e = r and catalogue[r.model]
    if not r or not e or r.status == 'repossessed' then return fail('err_vehicle') end
    local v = spawned[r.id]
    if v and DoesEntityExist(v) then return fail('err_out') end
    local cost = Dealer.repairCost(tonumber(r.engine) or 1000, tonumber(r.body) or 1000, tonumber(r.tank) or 1000)
    if cost <= 0 then return fail('err_nodamage') end
    if not Dealer.takeMoney(src, cost, 'service:repair', Config.PayDepositFrom) then return fail('err_funds') end
    Dealer.payTax(cost)
    MySQL.update('UPDATE rsg_dealership_vehicles SET engine = 1000, body = 1000, tank = 1000 WHERE id = ?', { r.id })
    Dealer.notify(src, 'repaired', e.label, cost)
    return Dealer.state(src)
end)

AddEventHandler('playerDropped', function() stamps[source] = nil end)
AddEventHandler('rsg-core:server:playerUnloaded', function(src) stamps[src] = nil end)
