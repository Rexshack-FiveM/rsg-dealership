-- Players sell or give their own car to another player. The car stands next to both of them and the other player has to say yes.
-- The money goes straight from one player to the other; the car keeps its plate, damage, parts and what lies in it.
local core = exports['rsg-core']
local C = Config.PlayerSales or { Enabled = false }
local fail, spawned, owners, moving = Dealer.fail, Dealer.spawned, Dealer.owners, Dealer.moving
local offers = {}  -- [src of the buyer] = what they are asked
local askedAt = {} -- [src of the seller] = GetGameTimer() of the last offer
local nextId = 0

local function notify(src, key, kind, ...) core:Notify(src, { description = L(key, ...), type = kind, icon = 'car' }) end

local function nameOf(src)
    local d = core:GetPlayerData(src)
    local ci = d and d.charinfo or {}
    return (('%s %s'):format(ci.firstname or '', ci.lastname or ''):gsub('^%s+', ''):gsub('%s+$', '')):sub(1, 60)
end

local function carOf(netId)
    netId = math.type(netId) == 'integer' and netId
    local ent = Dealer.ready and netId and NetworkGetEntityFromNetworkId(netId)
    if not ent or ent == 0 or not DoesEntityExist(ent) then return nil end
    for id, v in pairs(spawned) do if v == ent then return id, ent end end
end

-- In cuffs or in jail nobody trades.
local function held(src)
    if GetResourceState('rsg-police') ~= 'started' then return false end
    local ok, yes = pcall(function() return exports['rsg-police']:IsCuffed(src) or exports['rsg-police']:IsJailed(src) end)
    return ok and yes == true
end

local function beside(src, ent, extra)
    local ped = GetPlayerPed(src)
    if not ped or ped == 0 or GetPlayerRoutingBucket(src) ~= GetEntityRoutingBucket(ent) then return false end
    return #(GetEntityCoords(ped) - GetEntityCoords(ent)) <= C.Distance + (extra or 0.0)
end

-- May this player trade this car now? Returns the id and entity of the car, or nil and an error key. Does not wait for anything.
local function sellable(src, netId)
    if not C.Enabled then return nil, 'err_generic' end
    if core:IsDead(src) ~= false or held(src) then return nil, 'err_dead' end
    local id, ent = carOf(netId)
    if not id then return nil, 'err_vehicle' end
    if owners[id] ~= core:GetCitizenId(src) then return nil, 'err_key' end
    if moving[id] then return nil, 'err_busy' end
    if not beside(src, ent) then return nil, 'err_near_car' end
    if #(GetEntityVelocity(ent)) > 1.0 then return nil, 'err_sale_moving' end
    if Entity(ent).state.rsg_carmeet then return nil, 'err_sale_show' end -- on show at the car meet, which keeps it locked for its owner
    return id, ent
end

local function read(id)
    local r = MySQL.single.await('SELECT model, plate, status FROM rsg_dealership_vehicles WHERE id = ?', { id })
    if not r or r.status == 'repossessed' then return nil, 'err_vehicle' end
    if r.status ~= 'owned' then return nil, 'err_sale_financed' end
    r.car = Dealer.catalogue[r.model]
    r.label = r.car and r.car.label or r.model
    return r
end

local function near(src, ent)
    local list = {}
    for _, p in ipairs(GetPlayers()) do
        p = tonumber(p)
        if p ~= src and core:IsDead(p) == false and beside(p, ent) then list[#list + 1] = { id = p, name = nameOf(p) } end
    end
    return list
end

local function drop(buyer)
    if not offers[buyer] then return end
    offers[buyer] = nil
    TriggerClientEvent('rsg-dealership:client:saleOffer', buyer, nil)
end

---------------------------------------------------------------- the seller
Callback.register('saleInfo', function(src, netId)
    local id, ent = sellable(src, netId)
    if not id then return fail(ent) end
    local r, err = read(id)
    if not r then return fail(err) end
    if not DoesEntityExist(ent) then return fail('err_vehicle') end
    return { ok = true, label = r.label, plate = r.plate, people = near(src, ent), list = r.car and r.car.price or nil, max = C.MaxPrice }
end)

-- price 0 is a gift.
Callback.register('saleOffer', function(src, netId, buyer, price)
    price, buyer = math.type(price) == 'integer' and price, math.type(buyer) == 'integer' and buyer
    if not price or price < 0 or price > C.MaxPrice then return fail('err_value') end
    if not buyer or buyer == src then return fail('err_sale_person') end
    local id, ent = sellable(src, netId)
    if not id then return fail(ent) end
    local now = GetGameTimer()
    if askedAt[src] and now - askedAt[src] < C.Cooldown * 1000 then return fail('err_busy') end
    for _, o in pairs(offers) do if o.seller == src then return fail('err_sale_wait') end end
    askedAt[src] = now
    local r, err = read(id)
    if not r then return fail(err) end
    -- The database was asked, so look again at everything that may have changed.
    local again, ent2 = sellable(src, netId)
    if again ~= id then return fail(again and 'err_vehicle' or ent2) end
    local cid = core:GetCitizenId(buyer)
    if not cid or core:IsDead(buyer) ~= false or not beside(buyer, ent) then return fail('err_sale_person') end
    if offers[buyer] then return fail('err_sale_asked') end
    nextId = nextId + 1
    local fuel, e, b, t = Dealer.snapshot(id)
    if not fuel then return fail('err_vehicle') end
    local o = { id = nextId, car = id, net = netId, plate = r.plate, label = r.label, price = price, seller = src, sellerCid = core:GetCitizenId(src), buyerCid = cid,
        fee = price > 0 and C.BankFee and Economy.Fee('transfer', price) or 0 }
    offers[buyer] = o
    TriggerClientEvent('rsg-dealership:client:saleOffer', buyer, { id = o.id, seller = nameOf(src), label = o.label, plate = o.plate, price = price, fee = o.fee,
        fuel = math.floor(fuel + 0.5), health = math.floor((e + b + t) / 30 + 0.5), cash = core:GetMoney(buyer, 'cash') or 0, bank = core:GetMoney(buyer, 'bank') or 0 })
    SetTimeout(C.OfferSeconds * 1000, function()
        if offers[buyer] ~= o then return end
        drop(buyer)
        if core:GetCitizenId(src) == o.sellerCid then notify(src, 'sale_no_answer', 'warn') end
    end)
    return { ok = true }
end)

---------------------------------------------------------------- the buyer
-- The car changes hands. From the money on nothing else can happen to the car (moving). Returns an error key when it did not work.
local function trade(buyer, o, account)
    local fee = account == 'bank' and o.fee or 0
    if o.price > 0 and not core:RemoveMoney(buyer, account, o.price, 'transfer:vehicle_out') then return 'err_funds' end
    if fee > 0 and not core:RemoveMoney(buyer, account, fee, 'fee:transfer') then
        core:PayCharacter(o.buyerCid, account, o.price, 'transfer:vehicle_back')
        return 'err_funds'
    end
    moving[o.car] = true
    local sql = "UPDATE rsg_dealership_vehicles SET citizenid = ? WHERE id = ? AND citizenid = ? AND status = 'owned'"
    local ok, rows = pcall(MySQL.update.await, sql, { o.buyerCid, o.car, o.sellerCid })
    local done = ok and rows == 1
    if done and o.price > 0 and not core:PayCharacter(o.sellerCid, account, o.price, 'transfer:vehicle_in') then
        done = false -- the seller cannot be paid: the car goes back
        pcall(MySQL.update.await, sql, { o.sellerCid, o.car, o.buyerCid })
    end
    if done then
        local ent = spawned[o.car]
        if ent then
            owners[o.car] = o.buyerCid
            if DoesEntityExist(ent) then Entity(ent).state:set('rsg_owner', o.buyerCid, true) end
        end
    end
    moving[o.car] = nil
    if not done then
        if not ok then print(('^1[rsg-dealership] sale of car %s: %s^0'):format(o.car, tostring(rows))) end
        if o.price > 0 then core:PayCharacter(o.buyerCid, account, o.price, 'transfer:vehicle_back') end
        if fee > 0 then core:PayCharacter(o.buyerCid, account, fee, 'refund:transfer') end
        return 'err_generic'
    end
    if fee > 0 then Economy.Deposit(fee, 'transfer fee') end
end

-- account: 'bank' or 'cash' to say yes, anything else is a no.
Callback.register('saleAnswer', function(buyer, offerId, account)
    local o = offers[buyer]
    if not o or o.id ~= offerId then return fail('err_sale_late') end
    local seller = o.seller
    if account ~= 'bank' and account ~= 'cash' then
        offers[buyer] = nil
        notify(seller, 'sale_declined', 'warn')
        return { ok = true }
    end
    local err
    if core:GetCitizenId(buyer) ~= o.buyerCid or core:GetCitizenId(seller) ~= o.sellerCid then err = 'err_sale_late' end
    if not err and (core:IsDead(buyer) ~= false or held(buyer)) then return fail('err_dead') end
    if not err then
        local id, ent = sellable(seller, o.net)
        if id ~= o.car then err = 'err_sale_late'
        elseif not beside(buyer, ent) then return fail('err_near_car') end
    end
    if err then
        offers[buyer] = nil
        if core:GetCitizenId(seller) == o.sellerCid then notify(seller, 'sale_off', 'warn') end
        return fail(err)
    end
    -- The buyer keeps the offer when the money is short, so they can choose the other account.
    if (core:GetMoney(buyer, account) or 0) < o.price + (account == 'bank' and o.fee or 0) then return fail('err_funds') end
    offers[buyer] = nil
    local sellerName, buyerName = nameOf(seller), nameOf(buyer)
    err = trade(buyer, o, account)
    if err then
        if core:GetCitizenId(seller) == o.sellerCid then notify(seller, 'sale_off', 'warn') end
        return fail(err)
    end
    TriggerEvent('rsg-dealership:server:ownerChanged', o.plate, o.buyerCid, o.sellerCid)
    local gift = o.price == 0
    if core:GetCitizenId(buyer) == o.buyerCid then notify(buyer, gift and 'sale_got' or 'sale_bought', 'success', o.label, o.plate, not gift and o.price or nil) end
    if core:GetCitizenId(seller) == o.sellerCid then notify(seller, gift and 'sale_given' or 'sale_sold', 'success', o.label, o.plate, buyerName, not gift and o.price or nil) end
    if Config.LogPlayerSales ~= false then
        core:Log('dealership', gift and 'player_gift' or 'player_sale', { src = seller, target = buyer, title = gift and 'Car given to another player' or 'Car sold to another player',
            level = o.price >= Config.LogAlert and 'alert' or gift and 'warn' or 'success', fields = {
                { name = 'Car', value = o.label }, { name = 'Plate', value = o.plate }, { name = 'From', value = ('%s (%s)'):format(sellerName, o.sellerCid) }, { name = 'To', value = ('%s (%s)'):format(buyerName, o.buyerCid) },
                { name = 'Price', value = gift and 'gift' or '$' .. o.price }, { name = 'Paid from', value = gift and '-' or account }, { name = 'Fee', value = '$' .. (account == 'bank' and o.fee or 0) } } })
    end
    return { ok = true }
end)

-- Somebody leaves: their offers are gone, and the other one hears about it. Server IDs are used again.
local function gone(src)
    askedAt[src] = nil
    local mine = offers[src]
    offers[src] = nil
    if mine then notify(mine.seller, 'sale_off', 'warn') end
    for buyer, o in pairs(offers) do
        if o.seller == src then
            drop(buyer)
            notify(buyer, 'sale_off', 'warn')
        end
    end
end
AddEventHandler('playerDropped', function() gone(source) end)
AddEventHandler('rsg-core:server:playerUnloaded', gone)
