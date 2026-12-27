-- Buying (in full or on hire purchase), instalments, repossession and collecting cars.
local core = exports['rsg-core']
local catalogue, stock, fail = Dealer.catalogue, Dealer.stock, Dealer.fail
local HP = Config.HirePurchase
local stamps, busy = {}, {} -- per src. Cleared on drop: Enhanced reuses server IDs.
local spawned, owners = Dealer.spawned, Dealer.owners

local validDeposit = {}
for _, p in ipairs(HP.Deposits) do validDeposit[p] = true end

local function ctx(src)
    local d = Dealer.ready and core:GetPlayerData(src)
    if not d then return nil, 'err_generic' end
    if d.metadata and d.metadata.dead then return nil, 'err_dead' end
    return d
end

-- The dealership the player is standing at (from the server-side position).
local function dealerAt(src)
    local ped = GetPlayerPed(src)
    if not ped or ped == 0 then return nil end
    local c = GetEntityCoords(ped)
    for _, dealer in ipairs(Config.Dealerships) do
        if #(c - dealer.coords) <= Config.InteractDistance + 3.0 then return dealer end
    end
end

local function imageFor(e)
    if e.image then return e.image end
    if type(Config.ImageUrl) == 'string' and Config.ImageUrl ~= '' then return (Config.ImageUrl:gsub('{model}', e.model)) end
end

local collecting = Dealer.moving -- vehicle ids being spawned or put away right now

local function ready(src)
    local now = GetGameTimer()
    if stamps[src] and now - stamps[src] < Config.Cooldown then return false end
    stamps[src] = now
    return true
end

local function takeMoney(src, amount, reason, accounts)
    local d = core:GetPlayerData(src)
    if not d then return nil end
    for _, acc in ipairs(accounts) do
        if (d.money[acc] or 0) >= amount and core:RemoveMoney(src, acc, amount, reason) then return acc end
    end
end

-- deposit, instalments and what the whole deal costs. pct 100 is paying in full.
local function quote(price, pct, termIdx)
    if pct >= 100 then return { deposit = price, financed = 0, n = 0, instalment = 0, total = price } end
    local t = HP.Terms[termIdx]
    if not t then return nil end
    local deposit = math.ceil(price * pct / 100)
    local financed = price - deposit
    local inst = math.ceil(math.ceil(financed * (1 + t.rate / 100)) / t.n)
    return { deposit = deposit, financed = financed, n = t.n, rate = t.rate, instalment = inst, total = deposit + inst * t.n }
end

local function newPlate()
    local chars, out = 'ABCDEFGHJKLMNPQRSTUVWXYZ0123456789', ''
    for _ = 1, 8 do
        local n = math.random(#chars)
        out = out .. chars:sub(n, n)
    end
    return out
end

-- The best discount coupon the player holds: percent (1 to MaxPercent) and its slot. The metadata is read on the server only.
local function bestCoupon(src)
    local C = Config.Coupon
    if not C or not C.Item then return 0 end
    local inv, best, slot = exports['rsg-inventory'], 0, nil
    for _, s in ipairs(inv:GetSlotsWithItem(src, C.Item) or {}) do
        local it = inv:GetSlot(src, s)
        local p = it and it.metadata and math.tointeger(tonumber(it.metadata.percent))
        if p and p > best and p <= C.MaxPercent then best, slot = p, s end
    end
    return best, slot
end

-- Price after the coupon, rounded up to a whole dollar (the screen uses the same sum).
local function discounted(price, pct)
    return pct > 0 and math.max(1, math.ceil(price * (100 - pct) / 100)) or price
end

local function payTax(amount)
    local tax = tonumber(Economy.Collect(amount, 'sales tax: dealership')) or 0
    Dealer.addFunds(amount - tax)
end

---------------------------------------------------------------- the screen
local function mine(cid)
    local rows = MySQL.query.await("SELECT id, model, plate, price, deposit, financed, instalment, terms, paid, missed, next_due, status, fuel, engine, body, tank, place FROM rsg_dealership_vehicles WHERE citizenid = ? AND status <> 'repossessed' ORDER BY id", { cid }) or {}
    local now, out = os.time(), {}
    for _, r in ipairs(rows) do
        local e = catalogue[r.model]
        local left = r.terms - r.paid
        local out_ = spawned[r.id] and DoesEntityExist(spawned[r.id]) or false
        local fuel, eng, body, tank = r.fuel, r.engine, r.body, r.tank
        if out_ and Dealer.snapshot then fuel, eng, body, tank = Dealer.snapshot(r.id) end
        fuel, eng, body, tank = tonumber(fuel) or 50, tonumber(eng) or 1000, tonumber(body) or 1000, tonumber(tank) or 1000
        local where = Dealer.where(r)
        local locked = out_ and Entity(spawned[r.id]).state.rsg_locked or false
        out[#out + 1] = { id = r.id, model = r.model, label = e and e.label or r.model, plate = r.plate, status = r.status, instalment = r.instalment, left = left, terms = r.terms, paid = r.paid,
            balance = r.status == 'financed' and left * r.instalment or 0, missed = r.missed, nextIn = r.status == 'financed' and (r.next_due - now) or nil, out = out_,
            fuel = math.floor(fuel + 0.5), health = math.floor((eng + body + tank) / 30 + 0.5), where = where, here = where.kind == 'dealer', repair = where.kind == 'dealer' and Dealer.repairCost(eng, body, tank) or 0, locked = locked and true or false }
    end
    return out
end

local function state(src)
    local d, err = ctx(src)
    if not d then return fail(err) end
    local dealer = dealerAt(src)
    if not dealer then return fail('err_far') end
    local list = {}
    local coupon = bestCoupon(src)
    for _, e in ipairs(Config.Vehicles) do
        local have = stock[e.model] or 0
        local retail = Dealer.retail(e.model)
        list[#list + 1] = { model = e.model, label = e.label, class = e.class, image = imageFor(e), price = retail and discounted(retail, coupon), was = coupon > 0 and retail or nil, stock = have, max = e.max, eta = Dealer.eta(e.model) }
    end
    local count = MySQL.scalar.await("SELECT COUNT(*) FROM rsg_dealership_vehicles WHERE citizenid = ? AND status = 'financed'", { d.citizenid }) or 0
    return { ok = true, dealer = dealer.label, cash = d.money.cash or 0, bank = d.money.bank or 0, vehicles = list, mine = mine(d.citizenid),
        deposits = HP.Deposits, terms = HP.Terms, agreements = count, maxAgreements = HP.MaxAgreements, maxMissed = HP.MaxMissed, hours = HP.IntervalHours,
        admin = IsPlayerAceAllowed(src, Config.Ace), coupon = coupon }
end
Callback.register('state', state)

-- Read-only exports for other resources (rsg-phone Vehicles and Dealership apps).
-- GetCars: the character's cars with fuel, condition, agreement balance, where each one is (where = { kind, id, label }) and that position.
exports('GetCars', function(citizenid)
    if not Dealer.ready then return nil end
    local list = mine(tostring(citizenid))
    for _, c in ipairs(list) do
        local v = spawned[c.id]
        if c.out and v and DoesEntityExist(v) then
            local pos = GetEntityCoords(v)
            c.x, c.y = math.floor(pos.x * 10) / 10, math.floor(pos.y * 10) / 10
        else
            c.x, c.y = c.where.x, c.where.y
        end
    end
    return list
end)
-- GetCatalogue: every model with its current retail price and stock.
exports('GetCatalogue', function()
    local list = {}
    for _, e in ipairs(Config.Vehicles) do
        list[#list + 1] = { model = e.model, label = e.label, class = e.class, price = Dealer.retail(e.model), stock = stock[e.model] or 0 }
    end
    return list
end)

---------------------------------------------------------------- buying
Callback.register('buy', function(src, model, pct, termIdx)
    if busy[src] then return fail('err_busy') end
    busy[src] = true
    local ok, res = pcall(function()
        local d, err = ctx(src)
        if not d then return fail(err) end
        if not dealerAt(src) then return fail('err_far') end
        local e = type(model) == 'string' and catalogue[model]
        if not e then return fail('err_model') end
        pct, termIdx = math.tointeger(pct), math.tointeger(termIdx)
        if not pct or not validDeposit[pct] then return fail('err_value') end
        if not ready(src) then return fail('err_busy') end
        if (stock[model] or 0) < 1 then return fail('err_stock') end
        if pct < 100 then
            local n = MySQL.scalar.await("SELECT COUNT(*) FROM rsg_dealership_vehicles WHERE citizenid = ? AND status = 'financed'", { d.citizenid }) or 0
            if n >= HP.MaxAgreements then return fail('err_limit') end
        end
        local retail = Dealer.retail(model)
        local cpct, cslot = bestCoupon(src)
        local q = quote(discounted(retail, cpct), pct, termIdx)
        if not q then return fail('err_value') end
        if (stock[model] or 0) < 1 then return fail('err_stock') end -- the check above may have waited for the database
        local paidFrom = takeMoney(src, q.deposit, 'shop:dealership', Config.PayDepositFrom)
        if not paidFrom then return fail('err_funds') end
        Dealer.setStock(model, stock[model] - 1)
        -- the coupon is used up with the sale; if it cannot be taken (spent in the meantime) the sale is undone and the player pays the list price
        if cpct > 0 and exports['rsg-inventory']:RemoveItem(src, Config.Coupon.Item, 1, nil, cslot) ~= true then
            core:AddMoney(src, paidFrom, q.deposit, 'refund:dealership')
            Dealer.setStock(model, stock[model] + 1)
            return fail('err_generic')
        end

        local now, id, plate = os.time(), nil, nil
        local full = pct >= 100
        for _ = 1, 6 do
            plate = newPlate()
            local inserted, rowId = pcall(MySQL.insert.await, 'INSERT INTO rsg_dealership_vehicles (citizenid, model, plate, price, deposit, financed, instalment, terms, paid, missed, next_due, status, created) VALUES (?, ?, ?, ?, ?, ?, ?, ?, 0, 0, ?, ?, ?)',
                { d.citizenid, model, plate, q.total, q.deposit, q.financed, q.instalment, q.n, full and 0 or now + HP.IntervalHours * 3600, full and 'owned' or 'financed', now })
            if inserted and rowId then id = rowId break end
        end
        if not id then
            if cpct > 0 then exports['rsg-inventory']:AddItem(src, Config.Coupon.Item, 1, { percent = cpct }) end -- the coupon comes back
            core:PayCharacter(d.citizenid, paidFrom, q.deposit, 'refund:dealership') -- back to the account it came from
            Dealer.setStock(model, stock[model] + 1)
            return fail('err_generic')
        end
        payTax(q.deposit)
        Economy.Demand('veh:' .. model, 1)
        Dealer.notify(src, 'bought', e.label, plate)
        if cpct > 0 and Config.LogCoupon then
            Dealer.log('coupon', 'coupon', src, 'Vehicle discount coupon used', 'info', { { name = 'Car', value = e.label }, { name = 'Discount', value = cpct .. '%' }, { name = 'List price', value = '$' .. retail } })
        end
        Dealer.log('sale', 'sale', src, full and 'Car sold' or 'Car sold on hire purchase', q.total >= Config.LogAlert and 'alert' or 'success', {
            { name = 'Car', value = e.label }, { name = 'Plate', value = plate }, { name = 'Deposit', value = '$' .. q.deposit },
            { name = 'Instalments', value = full and 'paid in full' or ('%d x $%d'):format(q.n, q.instalment) }, { name = 'Total', value = '$' .. q.total } })
        return { ok = true, plate = plate }
    end)
    busy[src] = nil
    if not ok then
        print(('[rsg-dealership] buy failed: %s'):format(tostring(res)))
        return fail('err_generic')
    end
    return res
end)

---------------------------------------------------------------- hire purchase
local function row(src, id)
    local d = core:GetPlayerData(src)
    id = math.tointeger(id)
    if not d or not id then return nil end
    return MySQL.single.await('SELECT * FROM rsg_dealership_vehicles WHERE id = ? AND citizenid = ?', { id, d.citizenid })
end

local function despawn(id)
    local v = spawned[id]
    spawned[id], owners[id] = nil, nil -- first: a car that is removed while it is still listed counts as lost
    if v and DoesEntityExist(v) then DeleteEntity(v) end
end

-- A deleted character takes its agreements with it: the cars go back into stock.
AddEventHandler('rsg-core:server:characterDeleted', function(cid)
    local rows = MySQL.query.await('SELECT id, model, plate, status FROM rsg_dealership_vehicles WHERE citizenid = ?', { cid }) or {}
    for _, r in ipairs(rows) do
        despawn(r.id)
        TriggerEvent('rsg-dealership:server:carGone', r.plate)
        MySQL.update('DELETE FROM rsg_dealership_plates WHERE vehicle = ?', { r.id })
        if r.status ~= 'repossessed' and catalogue[r.model] then Dealer.setStock(r.model, (stock[r.model] or 0) + 1) end
    end
    if #rows > 0 then MySQL.update('DELETE FROM rsg_dealership_vehicles WHERE citizenid = ?', { cid }) end
end)

local function repossess(r, src)
    MySQL.update("UPDATE rsg_dealership_vehicles SET status = 'repossessed' WHERE id = ?", { r.id })
    despawn(r.id)
    TriggerEvent('rsg-dealership:server:carGone', r.plate)
    if catalogue[r.model] then Dealer.setStock(r.model, (stock[r.model] or 0) + 1) end
    Dealer.notify(src, 'repossessed', catalogue[r.model] and catalogue[r.model].label or r.model, r.plate)
    Dealer.log('payment', 'repossessed', src, 'Car repossessed', 'alert', { { name = 'Car', value = r.model }, { name = 'Plate', value = r.plate },
        { name = 'Paid', value = ('%d of %d instalments'):format(r.paid, r.terms) } })
end

-- Takes one instalment from the bank. early: the player chose to pay now, so the next date moves on one interval.
local function instalment(r, src, early)
    local d = core:GetPlayerData(src)
    local label = catalogue[r.model] and catalogue[r.model].label or r.model
    if d and (d.money.bank or 0) >= r.instalment and core:RemoveMoney(src, 'bank', r.instalment, 'shop:dealership_instalment') then
        local paid, now, interval = r.paid + 1, os.time(), HP.IntervalHours * 3600
        local done = paid >= r.terms
        local due = done and 0 or (early and r.next_due + interval or math.max(r.next_due + interval, now + math.floor(interval / 2)))
        -- awaited: the screen reads the agreement again right after this
        local rows = MySQL.update.await("UPDATE rsg_dealership_vehicles SET paid = ?, missed = 0, next_due = ?, status = ? WHERE id = ? AND paid = ? AND status = 'financed'",
            { paid, due, done and 'owned' or 'financed', r.id, r.paid })
        if rows ~= 1 then -- paid a moment ago from the other side (the automatic collection and the Pay button)
            core:PayCharacter(d.citizenid, 'bank', r.instalment, 'refund:dealership')
            return true
        end
        payTax(r.instalment)
        Dealer.notify(src, done and 'paid_off' or 'instalment_paid', label, r.instalment)
        Dealer.log('payment', 'instalment', src, done and 'Agreement paid off' or 'Instalment paid', 'info', { { name = 'Car', value = label }, { name = 'Plate', value = r.plate },
            { name = 'Amount', value = '$' .. r.instalment }, { name = 'Paid', value = ('%d of %d'):format(paid, r.terms) } })
        return true
    end
    return false, label
end

-- Instalments are taken from online owners only; the time a player is offline never counts against them.
local function collectDue()
    local due = MySQL.query.await("SELECT * FROM rsg_dealership_vehicles WHERE status = 'financed' AND next_due <= ?", { os.time() }) or {}
    if #due == 0 then return end
    local online = {}
    for _, id in ipairs(GetPlayers()) do
        local src = tonumber(id)
        local d = src and core:GetPlayerData(src)
        if d and not (d.metadata and d.metadata.dead) then online[d.citizenid] = src end
    end
    for _, r in ipairs(due) do
        local src = online[r.citizenid]
        if src then
            local ok, label = instalment(r, src, false)
            if not ok then
                local missed = r.missed + 1
                if missed >= HP.MaxMissed then
                    repossess(r, src)
                else
                    MySQL.update('UPDATE rsg_dealership_vehicles SET missed = ?, next_due = ? WHERE id = ?', { missed, os.time() + HP.RetryHours * 3600, r.id })
                    Dealer.notify(src, 'instalment_missed', label, r.instalment, missed, HP.MaxMissed)
                    Dealer.log('payment', 'missed', src, 'Instalment missed', 'warn', { { name = 'Car', value = label }, { name = 'Plate', value = r.plate },
                        { name = 'Missed', value = ('%d of %d'):format(missed, HP.MaxMissed) } })
                end
            end
        end
    end
end

CreateThread(function()
    while not Dealer.ready do Wait(500) end
    while true do
        Wait(60000)
        local ok, err = pcall(collectDue)
        if not ok then print(('[rsg-dealership] instalment check failed: %s'):format(tostring(err))) end
    end
end)

Callback.register('payNow', function(src, id)
    local d, err = ctx(src)
    if not d then return fail(err) end
    if not ready(src) then return fail('err_busy') end
    local r = row(src, id)
    if not r or r.status ~= 'financed' then return fail('err_vehicle') end
    if not instalment(r, src, true) then return fail('err_funds') end
    return state(src)
end)

Callback.register('settle', function(src, id)
    local d, err = ctx(src)
    if not d then return fail(err) end
    if not ready(src) then return fail('err_busy') end
    local r = row(src, id)
    if not r or r.status ~= 'financed' then return fail('err_vehicle') end
    local left = r.terms - r.paid
    local interest = math.max(0, left * r.instalment - math.ceil(r.financed * left / r.terms))
    local amount = left * r.instalment - math.floor(interest * HP.SettleDiscount / 100)
    local from = takeMoney(src, amount, 'shop:dealership_instalment', { 'bank', 'cash' })
    if not from then return fail('err_funds') end
    local rows = MySQL.update.await("UPDATE rsg_dealership_vehicles SET paid = terms, missed = 0, next_due = 0, status = 'owned' WHERE id = ? AND paid = ? AND status = 'financed'", { r.id, r.paid })
    if rows ~= 1 then
        core:PayCharacter(d.citizenid, from, amount, 'refund:dealership')
        return fail('err_busy')
    end
    payTax(amount)
    Dealer.notify(src, 'settled', catalogue[r.model] and catalogue[r.model].label or r.model)
    Dealer.log('payment', 'settled', src, 'Agreement settled early', 'info', { { name = 'Car', value = r.model }, { name = 'Plate', value = r.plate }, { name = 'Paid', value = '$' .. amount } })
    return state(src)
end)

---------------------------------------------------------------- collecting
-- Makes the car of row r at a spot and hands it to src. Returns the vehicle, or nil. The spawn waits: collecting stops a second car.
local function bringOut(src, cid, r, e, at)
    if collecting[r.id] or spawned[r.id] then return nil end
    collecting[r.id] = true
    -- Only one request can take the car away from the place where it was read.
    local ok, rows = pcall(MySQL.update.await, "UPDATE rsg_dealership_vehicles SET place = 'out' WHERE id = ? AND place = ? AND status <> 'repossessed'", { r.id, r.place })
    if not ok or rows ~= 1 then collecting[r.id] = nil return nil end
    local veh = CreateVehicleServerSetter(GetHashKey(r.model), e.type or 'automobile', at.x, at.y, at.z, at.w)
    local tries = 0
    while (not veh or veh == 0 or not DoesEntityExist(veh)) and tries < 40 do Wait(50) tries = tries + 1 end
    if not veh or veh == 0 or not DoesEntityExist(veh) then
        pcall(MySQL.update.await, 'UPDATE rsg_dealership_vehicles SET place = ? WHERE id = ?', { r.place, r.id })
        collecting[r.id] = nil
        return nil
    end
    SetVehicleNumberPlateText(veh, r.plate)
    Entity(veh).state:set('rsg_owner', cid, true)
    spawned[r.id], owners[r.id] = veh, cid
    collecting[r.id] = nil
    Dealer.prepare(veh, r, src)
    TriggerEvent('rsg-dealership:server:carSpawned', veh, r.plate)
    return veh
end

Callback.register('collect', function(src, id)
    local d, err = ctx(src)
    if not d then return fail(err) end
    local dealer = dealerAt(src)
    if not dealer then return fail('err_far') end
    if not ready(src) then return fail('err_busy') end
    local r = row(src, id)
    local e = r and catalogue[r.model]
    if not r or not e or r.status == 'repossessed' then return fail('err_vehicle') end
    if collecting[r.id] then return fail('err_busy') end -- the spawn below yields: a second request must not make a second car
    if spawned[r.id] then return fail('err_out') end
    if Dealer.where(r).kind ~= 'dealer' then return fail('err_elsewhere') end
    local fee, feeFrom = 0, nil
    local kind, reason = Dealer.placeOf(r)
    if kind == 'impound' and reason ~= 'restart' then -- there is no impound lot without rsg-garages: a lost car costs a fee here
        fee = Config.Collect.ReplaceFee
        if fee > 0 then
            feeFrom = takeMoney(src, fee, 'shop:dealership', Config.PayDepositFrom)
            if not feeFrom then return fail('err_funds') end
        end
    end
    if not bringOut(src, d.citizenid, r, e, dealer.bay) then
        if fee > 0 then core:PayCharacter(d.citizenid, feeFrom, fee, 'refund:dealership') end
        return fail('err_generic')
    end
    if fee > 0 then payTax(fee) end
    Dealer.notify(src, fee > 0 and 'collected_fee' or 'collected', e.label, fee > 0 and fee or r.plate, r.plate)
    return state(src)
end)

Callback.register('returnCar', function(src, id)
    local d, err = ctx(src)
    if not d then return fail(err) end
    local dealer = dealerAt(src)
    if not dealer then return fail('err_far') end
    local r = row(src, id)
    local v = r and spawned[r.id]
    if not v or not DoesEntityExist(v) then return fail('err_vehicle') end
    local c, b = GetEntityCoords(v), dealer.bay
    if #(c - vector3(b.x, b.y, b.z)) > Config.Collect.ReturnDistance then return fail('err_near') end
    if not Dealer.putAway(r.id, 'dealer') then return fail('err_generic') end
    Dealer.notify(src, 'returned')
    return state(src)
end)

-- For garages of other resources (rsg-garages, rsg-housing), which check the position of the player themselves.
-- StoreCar: saves the player's own car and puts it away at a place: 'garage:<id>', 'home:<id>' or 'dealer' (the default).
-- Returns the plate, or nil and an error key.
exports('StoreCar', function(src, netId, place)
    place = place == nil and 'dealer' or place
    if not Dealer.validPlace(place) then return nil, 'err_generic' end
    src, netId = tonumber(src), math.tointeger(netId)
    local d = ctx(src)
    local ent = d and netId and NetworkGetEntityFromNetworkId(netId)
    if not ent or ent == 0 or not DoesEntityExist(ent) then return nil, 'err_vehicle' end
    local id
    for k, v in pairs(spawned) do if v == ent then id = k end end
    if not id then return nil, 'err_vehicle' end
    if owners[id] ~= d.citizenid then return nil, 'err_key' end
    local plate = MySQL.scalar.await('SELECT plate FROM rsg_dealership_vehicles WHERE id = ?', { id })
    if not plate or spawned[id] ~= ent then return nil, 'err_vehicle' end
    if not Dealer.putAway(id, place) then return nil, 'err_generic' end
    return plate
end)
-- SpawnCar: brings a put away car out at a spot (vector4). from: the place it has to be at, or 'impound' for every reason.
-- Returns true, or false and an error key.
exports('SpawnCar', function(src, plate, at, from)
    src = tonumber(src)
    local d, err = ctx(src)
    if not d then return false, err end
    local r = MySQL.single.await('SELECT * FROM rsg_dealership_vehicles WHERE plate = ? AND citizenid = ?', { tostring(plate), d.citizenid })
    local e = r and catalogue[r.model]
    if not r or not e or r.status == 'repossessed' then return false, 'err_vehicle' end
    if spawned[r.id] or collecting[r.id] or r.place == 'out' then return false, 'err_out' end
    local kind = r.place:match('^[^:]+')
    if from and r.place ~= from and not (from == 'impound' and kind == 'impound') then return false, 'err_elsewhere' end
    if not bringOut(src, d.citizenid, r, e, at) then return false, 'err_generic' end
    return true
end)

AddEventHandler('playerDropped', function() stamps[source], busy[source] = nil, nil end)
AddEventHandler('rsg-core:server:playerUnloaded', function(src) stamps[src], busy[src] = nil, nil end)

-- shared with vehicles.lua
Dealer.dealerAt, Dealer.row, Dealer.ctx, Dealer.takeMoney, Dealer.payTax, Dealer.ready_, Dealer.state = dealerAt, row, ctx, takeMoney, payTax, ready, state

---------------------------------------------------------------- prizes
-- exports['rsg-dealership']:GiveVehicle(src, model, reason): hands a catalogue car to a player as an owned car (no stock used, no payment).
-- Returns the plate, or nil and an error key. Used by rsg-casino for the podium car.
exports('GiveVehicle', function(src, model, reason)
    local e = type(model) == 'string' and catalogue[model]
    if not e then return nil, 'err_model' end
    local d = core:GetPlayerData(src)
    if not d or not d.citizenid then return nil, 'err_generic' end
    local now, plate, id = os.time(), nil, nil
    for _ = 1, 6 do
        plate = newPlate()
        local inserted, rowId = pcall(MySQL.insert.await, "INSERT INTO rsg_dealership_vehicles (citizenid, model, plate, price, deposit, financed, instalment, terms, paid, missed, next_due, status, created) VALUES (?, ?, ?, 0, 0, 0, 0, 0, 0, 0, 0, 'owned', ?)",
            { d.citizenid, model, plate, now })
        if inserted and rowId then id = rowId break end
    end
    if not id then return nil, 'err_generic' end
    Dealer.notify(src, 'bought', e.label, plate)
    Dealer.log('sale', 'prize', src, 'Car given as a prize', 'alert', { { name = 'Car', value = e.label }, { name = 'Plate', value = plate }, { name = 'Reason', value = tostring(reason or 'prize') } })
    return plate
end)

-- The coupon item is created the first time the resource runs (it is also seeded by rsg-inventory's items sql).
CreateThread(function()
    Wait(2500)
    local C = Config.Coupon
    if not C or not C.Item or GetResourceState('rsg-inventory') ~= 'started' then return end
    local ok, row = pcall(MySQL.scalar.await, 'SELECT name FROM rsg_items WHERE name = ?', { C.Item })
    if ok and not row then
        exports['rsg-inventory']:AddItemDefinition(C.Item, { label = 'Vehicle discount coupon', weight = 10, stack = 5, description = 'Takes a percentage off your next car at the dealership.' })
    end
end)
