-- Custom number plates: the rules for the text, and giving a collected car another plate.
-- Other resources save things by plate (rsg-customs, rsg-inventory, rsg-anpr). They follow with the event rsg-dealership:server:plateChanged.
local C = Config.Plates
local spawned, owners, moving = Dealer.spawned, Dealer.owners, Dealer.moving
local LIKE = { ['0'] = 'O', ['1'] = 'I', ['3'] = 'E', ['4'] = 'A', ['5'] = 'S' }

local function key(text) return (text:gsub(' ', '')) end
local function letters(text) return (key(text):gsub('%d', LIKE)) end

-- The text as it goes on the plate, or nil and an error key.
local function clean(text)
    if type(text) ~= 'string' or #text > 32 then return nil, 'err_plate_text' end
    text = text:upper():gsub('%s+', ' '):gsub('^ ', ''):gsub(' $', '')
    if text:find('[^A-Z0-9 ]') or #text > math.min(8, C.Max) or #key(text) < math.max(1, C.Min) then return nil, 'err_plate_text' end
    for _, word in ipairs(C.Blocked) do
        if letters(text):find(letters(word), 1, true) then return nil, 'err_plate_blocked' end
    end
    for _, word in ipairs(C.Reserved) do
        local digits = key(text):sub(1, #word) == word and key(text):sub(#word + 1)
        if digits and digits:find('^%d%d%d%d?$') then return nil, 'err_plate_blocked' end
    end
    return text
end

local function kept() return os.time() - C.KeepDays * 86400 end

local function carOf(netId)
    netId = math.tointeger(netId)
    local ent = Dealer.ready and netId and NetworkGetEntityFromNetworkId(netId)
    if not ent or ent == 0 or not DoesEntityExist(ent) then return nil end
    for id, v in pairs(spawned) do if v == ent then return id, ent end end
end

-- Second value: the row of the car, or an error key.
local function check(id, text)
    local err
    text, err = clean(text)
    if not text then return nil, err end
    local r = MySQL.single.await("SELECT plate, model FROM rsg_dealership_vehicles WHERE id = ? AND status <> 'repossessed'", { id })
    if not r then return nil, 'err_vehicle' end
    if r.plate == text then return nil, 'err_plate_same' end
    if MySQL.scalar.await("SELECT id FROM rsg_dealership_vehicles WHERE REPLACE(plate, ' ', '') = ? AND id <> ? LIMIT 1", { key(text), id })
        or MySQL.scalar.await("SELECT vehicle FROM rsg_dealership_plates WHERE REPLACE(plate, ' ', '') = ? AND vehicle <> ? AND changed > ? LIMIT 1", { key(text), id, kept() }) then
        return nil, 'err_plate_taken'
    end
    return text, r
end

-- CheckPlate: may this collected car have this plate? Returns the text as it will be written, or nil and an error key.
exports('CheckPlate', function(netId, text)
    local id = carOf(netId)
    if not id then return nil, 'err_vehicle' end
    local ok, err = check(id, text)
    return ok, not ok and err or nil
end)

-- SetPlate: gives a collected car another plate, for good. The caller checks who may do that and takes the money.
-- Returns the new and the old plate, or nil and an error key.
local writing = false -- one at a time: two plates that differ only in their spaces are not stopped by the database
exports('SetPlate', function(netId, text)
    local id, ent = carOf(netId)
    if not id then return nil, 'err_vehicle' end
    if writing or moving[id] then return nil, 'err_generic' end
    writing, moving[id] = true, true -- the car cannot be put away meanwhile
    local ok, plate, r = pcall(function()
        local new, row = check(id, text)
        if not new then return nil, row end
        if MySQL.update.await('UPDATE rsg_dealership_vehicles SET plate = ? WHERE id = ? AND plate = ?', { new, id, row.plate }) ~= 1 then return nil, 'err_generic' end
        return new, row
    end)
    writing, moving[id] = false, nil
    if not ok then
        print(('^1[rsg-dealership] plate of car %s: %s^0'):format(id, tostring(plate)))
        return nil, 'err_generic'
    end
    if not plate then return nil, r end
    if spawned[id] == ent and DoesEntityExist(ent) then SetVehicleNumberPlateText(ent, plate) end
    TriggerEvent('rsg-dealership:server:plateChanged', r.plate, plate, GetHashKey(r.model), owners[id])
    MySQL.update('DELETE FROM rsg_dealership_plates WHERE plate = ? OR changed <= ?', { plate, kept() })
    MySQL.update('INSERT INTO rsg_dealership_plates (plate, vehicle, changed) VALUES (?, ?, ?) ON DUPLICATE KEY UPDATE vehicle = VALUES(vehicle), changed = VALUES(changed)', { r.plate, id, os.time() })
    return plate, r.plate
end)

-- FindPlate: the plate a car has now, for a plate it has or had in the last KeepDays days. Spaces do not matter. nil when there is no such car.
exports('FindPlate', function(text)
    if not Dealer.ready or type(text) ~= 'string' then return nil end
    text = key(text:upper():gsub('%s', ''))
    return MySQL.scalar.await("SELECT plate FROM rsg_dealership_vehicles WHERE REPLACE(plate, ' ', '') = ? LIMIT 1", { text })
        or MySQL.scalar.await("SELECT v.plate FROM rsg_dealership_plates p JOIN rsg_dealership_vehicles v ON v.id = p.vehicle WHERE REPLACE(p.plate, ' ', '') = ? AND p.changed > ? ORDER BY p.changed DESC LIMIT 1", { text, kept() })
end)
