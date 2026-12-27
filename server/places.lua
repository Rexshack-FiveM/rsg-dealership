-- Where every car is. One text per car in the column `place`:
--   dealer                 at the dealership (new cars, and cars that were returned there)
--   out                    in the world
--   garage:<id>            a public garage of rsg-garages
--   home:<id>              the garage of a home of rsg-housing
--   impound:<reason>       the impound lot of rsg-garages; reason: wreck, lost, restart, police or owner
-- When the resource that hands a car out is not running, the dealership does it, so nobody loses a car.
local core = exports['rsg-core']
local spawned, owners = Dealer.spawned, Dealer.owners
local moving = {} -- [id] = true while a car is being made or put away
Dealer.moving = moving
local wrecked = {} -- [id] = GetGameTimer() when it was first seen burnt out

local HANDLER = { garage = 'rsg-garages', impound = 'rsg-garages', home = 'rsg-housing' }
local PLACES = { dealer = true, garage = true, home = true }
local REASONS = { wreck = true, lost = true, restart = true, police = true, owner = true }

-- The game fills a short plate up with spaces, on both sides.
function Dealer.plateOf(veh) return ((GetVehicleNumberPlateText(veh) or ''):gsub('^%s+', ''):gsub('%s+$', '')) end

local function started(name) return GetResourceState(name) == 'started' end

function Dealer.validPlace(place)
    if type(place) ~= 'string' or #place > 40 then return false end
    local kind, id = place:match('^(%l+):?([%w_%-]*)$')
    return PLACES[kind] == true and (kind == 'dealer') == (id == '')
end

-- Kind and id of a row (id, place).
function Dealer.placeOf(r)
    if spawned[r.id] and DoesEntityExist(spawned[r.id]) then return 'out', '' end
    local kind, id = tostring(r.place or 'dealer'):match('^([^:]*):?(.*)$')
    if kind == 'out' then return 'impound', 'lost' end -- gone a moment ago
    return kind, id
end

-- For the screens: { kind, id, label, x, y }. kind is 'dealer' for every car that can be collected at the dealership.
function Dealer.where(r)
    local kind, id = Dealer.placeOf(r)
    if kind == 'out' then return { kind = kind } end
    local handler = HANDLER[kind]
    if handler and started(handler) then
        local ok, place = pcall(function() return exports[handler]:GetPlace(kind, id) end)
        place = ok and type(place) == 'table' and place or {}
        return { kind = kind, id = id, label = place.label, x = place.x, y = place.y }
    end
    local d = Config.Dealerships[1]
    return { kind = 'dealer', id = '', label = d.label, x = d.coords.x, y = d.coords.y }
end

local function onlineOwner(cid)
    for _, id in ipairs(GetPlayers()) do
        id = tonumber(id)
        if core:GetCitizenId(id) == cid then return id end
    end
end

local function tell(id, cid, reason)
    local r = MySQL.single.await('SELECT model, plate FROM rsg_dealership_vehicles WHERE id = ?', { id })
    if not r or not started('rsg-garages') then return end
    local car = Dealer.catalogue[r.model]
    local label = car and car.label or r.model
    Dealer.notify(onlineOwner(cid), reason == 'police' and 'impounded_police' or 'impounded', label, r.plate)
    if reason == 'wreck' or reason == 'lost' then
        Dealer.log('impound', 'impounded', nil, 'Car taken to the impound lot', 'info', { { name = 'Car', value = label }, { name = 'Plate', value = r.plate },
            { name = 'Owner', value = tostring(cid) }, { name = 'Reason', value = reason } })
    end
end

-- Takes a car out of the world and writes where it is now. From the first line on nobody else can do anything with the car. False: nothing changed.
function Dealer.putAway(id, place)
    local ent, cid = spawned[id], owners[id]
    if not ent or moving[id] then return false end
    moving[id] = true
    local fuel, e, b, t = Dealer.snapshot(id)
    spawned[id], owners[id] = nil, nil
    local ok, rows
    if fuel then
        ok, rows = pcall(MySQL.update.await, 'UPDATE rsg_dealership_vehicles SET place = ?, fuel = ?, engine = ?, body = ?, tank = ? WHERE id = ?', { place, fuel, e, b, t, id })
    else
        ok, rows = pcall(MySQL.update.await, 'UPDATE rsg_dealership_vehicles SET place = ? WHERE id = ?', { place, id })
    end
    moving[id] = nil
    if not ok then
        print(('^1[rsg-dealership] could not put away car %s: %s^0'):format(id, tostring(rows)))
        spawned[id], owners[id] = ent, cid
        return false
    end
    wrecked[id] = nil
    if fuel and DoesEntityExist(ent) then DeleteEntity(ent) end
    return true
end

local function impound(id, reason)
    local cid = owners[id]
    if not Dealer.putAway(id, 'impound:' .. reason) then return false end
    CreateThread(function() tell(id, cid, reason) end)
    return true
end

-- A car that disappears without being put away is lost. Entity numbers are used again, so this cannot wait for the next check.
AddEventHandler('entityRemoved', function(ent)
    for id, v in pairs(spawned) do
        if v == ent then
            local cid = owners[id]
            moving[id], spawned[id], owners[id], wrecked[id] = true, nil, nil, nil
            CreateThread(function()
                local ok, err = pcall(MySQL.update.await, "UPDATE rsg_dealership_vehicles SET place = 'impound:lost' WHERE id = ?", { id })
                moving[id] = nil
                if not ok then print(('^1[rsg-dealership] could not save lost car %s: %s^0'):format(id, tostring(err))) end
                tell(id, cid, 'lost')
            end)
            return
        end
    end
end)

-- Runs every Config.Damage.Interval seconds: cars that are gone or burnt out go to the impound lot.
function Dealer.watch()
    local gone = {}
    for id, v in pairs(spawned) do
        if not DoesEntityExist(v) then gone[id] = 'lost'
        elseif started('rsg-garages') and GetVehicleEngineHealth(v) <= -3900.0 then
            wrecked[id] = wrecked[id] or GetGameTimer()
            if GetGameTimer() - wrecked[id] >= Config.Collect.WreckMinutes * 60000 then gone[id] = 'wreck' end
        else wrecked[id] = nil end
    end
    for id, reason in pairs(gone) do impound(id, reason) end
end

---------------------------------------------------------------- start
-- Older tables have no column `place`. Cars that were parked at a home stay there, all others are at the dealership.
function Dealer.addPlaces()
    local function has(sql, args) return (tonumber(MySQL.scalar.await(sql, args)) or 0) > 0 end
    if has("SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'rsg_dealership_vehicles' AND COLUMN_NAME = 'place'", {}) then return end
    MySQL.query.await("ALTER TABLE rsg_dealership_vehicles ADD COLUMN place VARCHAR(40) NOT NULL DEFAULT 'dealer'")
    if not has("SELECT COUNT(*) FROM information_schema.TABLES WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'rsg_housing_cars'", {}) then return end
    for _, c in ipairs(MySQL.query.await('SELECT plate, home, citizenid FROM rsg_housing_cars') or {}) do
        MySQL.update.await('UPDATE rsg_dealership_vehicles SET place = ? WHERE plate = ? AND citizenid = ?', { 'home:' .. c.home, c.plate, c.citizenid })
    end
end

-- After a restart of only this resource the cars are still in the world: they are taken over again.
-- After a restart of the server they are not, and every car that was out is at the impound lot.
function Dealer.findCars()
    for _, veh in ipairs(GetAllVehicles()) do
        local cid = Entity(veh).state.rsg_owner
        if cid then
            local plate = Dealer.plateOf(veh)
            local r = MySQL.single.await("SELECT id FROM rsg_dealership_vehicles WHERE plate = ? AND citizenid = ? AND status <> 'repossessed'", { plate, cid })
            if r and not spawned[r.id] and DoesEntityExist(veh) then
                spawned[r.id], owners[r.id] = veh, cid
                MySQL.update.await("UPDATE rsg_dealership_vehicles SET place = 'out' WHERE id = ?", { r.id })
            end
        end
    end
    for _, r in ipairs(MySQL.query.await("SELECT id FROM rsg_dealership_vehicles WHERE place = 'out'") or {}) do
        if not spawned[r.id] then MySQL.update.await("UPDATE rsg_dealership_vehicles SET place = 'impound:restart' WHERE id = ?", { r.id }) end
    end
end

---------------------------------------------------------------- exports
local function empty(veh)
    for seat = -1, 8 do
        local ped = GetPedInVehicleSeat(veh, seat)
        if ped and ped ~= 0 then return false end
    end
    return true
end

-- ImpoundCar: takes an empty car out of the world to the impound lot. The caller checks who may do that.
-- Returns the plate and label, or nil and an error key.
exports('ImpoundCar', function(netId, reason)
    netId = math.tointeger(netId)
    if not Dealer.ready or not netId or not REASONS[reason] or not started('rsg-garages') then return nil, 'err_generic' end
    local ent = NetworkGetEntityFromNetworkId(netId)
    if not ent or ent == 0 or not DoesEntityExist(ent) then return nil, 'err_vehicle' end
    for id, v in pairs(spawned) do
        if v == ent then
            if not empty(ent) then return nil, 'err_occupied' end
            local r = MySQL.single.await('SELECT model, plate FROM rsg_dealership_vehicles WHERE id = ?', { id })
            if not r or spawned[id] ~= ent then return nil, 'err_vehicle' end
            if not empty(ent) then return nil, 'err_occupied' end
            if not impound(id, reason) then return nil, 'err_generic' end
            local car = Dealer.catalogue[r.model]
            return r.plate, car and car.label or r.model
        end
    end
    return nil, 'err_vehicle'
end)

-- SendHome: an empty car goes back to the dealership, free of charge (rsg-carmeet, for a car that was left behind). The caller checks who may do that.
-- Returns true, or false when somebody sits in it or it is not one of the cars from here.
exports('SendHome', function(netId)
    netId = math.tointeger(netId)
    local ent = Dealer.ready and netId and NetworkGetEntityFromNetworkId(netId)
    if not ent or ent == 0 or not DoesEntityExist(ent) then return false end
    for id, v in pairs(spawned) do
        if v == ent then return empty(ent) and Dealer.putAway(id, 'dealer') end
    end
    return false
end)

-- RecoverCar: an owner has their own car brought to the impound lot, for a car that is stuck or under water.
-- Nobody may be in it or close to it. Returns true, or false and an error key.
exports('RecoverCar', function(src, plate)
    local d, err = Dealer.ctx(tonumber(src))
    if not d then return false, err end
    if not started('rsg-garages') then return false, 'err_generic' end
    local r = MySQL.single.await('SELECT id FROM rsg_dealership_vehicles WHERE plate = ? AND citizenid = ?', { tostring(plate), d.citizenid })
    local ent = r and spawned[r.id]
    if not ent or not DoesEntityExist(ent) then return false, 'err_vehicle' end
    if not empty(ent) then return false, 'err_occupied' end
    local pos = GetEntityCoords(ent)
    for _, id in ipairs(GetPlayers()) do
        local ped = GetPlayerPed(id)
        if ped and ped ~= 0 and #(GetEntityCoords(ped) - pos) < Config.Collect.RecoverDistance then return false, 'err_people' end
    end
    if not impound(r.id, 'owner') then return false, 'err_generic' end
    return true
end)

-- GetPlaced: every car at a kind of place ('garage' or 'home'): a list of { plate, citizenid, id }, or nil when not ready yet.
exports('GetPlaced', function(kind)
    if not Dealer.ready or not PLACES[kind] then return nil end
    local list = MySQL.query.await("SELECT plate, citizenid, place FROM rsg_dealership_vehicles WHERE place LIKE ? AND status <> 'repossessed'", { kind .. ':%' }) or {}
    for _, c in ipairs(list) do c.id = c.place:match(':(.*)$') end
    return list
end)

-- SendToDealer: a car leaves a garage that is no longer there for its owner. Only when it is still at that place.
exports('SendToDealer', function(plate, from)
    if not Dealer.ready or not Dealer.validPlace(from) then return false end
    return MySQL.update.await("UPDATE rsg_dealership_vehicles SET place = 'dealer' WHERE plate = ? AND place = ?", { tostring(plate), from }) == 1
end)
