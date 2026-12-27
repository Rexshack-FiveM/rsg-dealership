-- Stock, funds and imports. sales.lua (buying, hire purchase, collecting) and admin.lua build on the Dealer table.
local core = exports['rsg-core']
Dealer = {}

local catalogue = {}
for _, v in ipairs(Config.Vehicles) do catalogue[v.model] = v end
Dealer.catalogue = catalogue

local stock, imports, funds = {}, {}, 0
Dealer.stock, Dealer.imports = stock, imports
Dealer.ready = false
Dealer.spawned, Dealer.owners = {}, {} -- agreement id -> vehicle entity / owner citizenid

function Dealer.fail(err) return { ok = false, err = err } end
function Dealer.funds() return funds end
-- type and icon per message key; anything not listed is a plain info
local NOTICE = {
    bought = { 'success', 'car' }, collected = { 'success', 'car' }, collected_fee = { 'success', 'car' }, repaired = { 'success', 'car' },
    paid_off = { 'success', 'money' }, settled = { 'success', 'money' }, instalment_paid = { 'info', 'money' },
    instalment_missed = { 'warn', 'money' }, repossessed = { 'error', 'car' }, returned = { 'info', 'car' }, impounded = { 'warn', 'car' }, impounded_police = { 'warn', 'car' },
}
function Dealer.notify(src, key, ...)
    if src and GetPlayerName(src) then
        local n = NOTICE[key]
        exports['rsg-core']:Notify(src, { description = L(key, ...), type = n and n[1] or 'info', icon = n and n[2] or nil })
    end
end

-- Discord (channel "dealership"). kind picks the config switch.
function Dealer.log(kind, event, src, title, level, fields)
    local on = ({ sale = Config.LogSales, payment = Config.LogPayments, import = Config.LogImports, impound = Config.LogImpound })[kind]
    if on == false then return end
    core:Log('dealership', event, { src = src, title = title, level = level or 'info', fields = fields })
end

---------------------------------------------------------------- database
local function saveFunds() MySQL.update('INSERT INTO rsg_dealership_state (name, value) VALUES (?, ?) ON DUPLICATE KEY UPDATE value = VALUES(value)', { 'funds', tostring(funds) }) end

local function saveStock(model)
    MySQL.update('INSERT INTO rsg_dealership_stock (model, count) VALUES (?, ?) ON DUPLICATE KEY UPDATE count = VALUES(count)', { model, stock[model] or 0 })
end

function Dealer.addFunds(delta)
    funds = math.max(0, math.min(Config.Import.FundsCap, funds + (math.tointeger(delta) or 0)))
    saveFunds()
    return funds
end

function Dealer.setStock(model, n)
    if not catalogue[model] then return end
    stock[model] = math.max(0, math.tointeger(n) or 0)
    saveStock(model)
end

MySQL.ready(function()
    if Config.AutoDatabase then
        MySQL.query.await('CREATE TABLE IF NOT EXISTS rsg_dealership_state (name VARCHAR(40) NOT NULL PRIMARY KEY, value VARCHAR(40) NOT NULL)')
        MySQL.query.await('CREATE TABLE IF NOT EXISTS rsg_dealership_stock (model VARCHAR(40) NOT NULL PRIMARY KEY, count INT NOT NULL DEFAULT 0)')
        MySQL.query.await('CREATE TABLE IF NOT EXISTS rsg_dealership_imports (id INT UNSIGNED NOT NULL AUTO_INCREMENT PRIMARY KEY, model VARCHAR(40) NOT NULL, qty INT NOT NULL, cost INT NOT NULL, ordered INT UNSIGNED NOT NULL, arrive INT UNSIGNED NOT NULL)')
        MySQL.query.await([[CREATE TABLE IF NOT EXISTS rsg_dealership_vehicles (id INT UNSIGNED NOT NULL AUTO_INCREMENT PRIMARY KEY, citizenid VARCHAR(12) NOT NULL, model VARCHAR(40) NOT NULL,
            plate VARCHAR(8) NOT NULL, price INT NOT NULL, deposit INT NOT NULL, financed INT NOT NULL, instalment INT NOT NULL, terms INT NOT NULL, paid INT NOT NULL DEFAULT 0,
            missed INT NOT NULL DEFAULT 0, next_due INT UNSIGNED NOT NULL DEFAULT 0, status VARCHAR(12) NOT NULL, created INT UNSIGNED NOT NULL, fuel FLOAT NOT NULL DEFAULT 50, engine FLOAT NOT NULL DEFAULT 1000, body FLOAT NOT NULL DEFAULT 1000, tank FLOAT NOT NULL DEFAULT 1000, place VARCHAR(40) NOT NULL DEFAULT 'dealer',
            UNIQUE KEY plate (plate), KEY citizenid (citizenid), KEY due (status, next_due))]])
        MySQL.query.await('CREATE TABLE IF NOT EXISTS rsg_dealership_plates (plate VARCHAR(8) NOT NULL PRIMARY KEY, vehicle INT UNSIGNED NOT NULL, changed INT UNSIGNED NOT NULL, KEY vehicle (vehicle))')
        for _, c in ipairs({ { 'fuel', 'FLOAT NOT NULL DEFAULT 50' }, { 'engine', 'FLOAT NOT NULL DEFAULT 1000' }, { 'body', 'FLOAT NOT NULL DEFAULT 1000' }, { 'tank', 'FLOAT NOT NULL DEFAULT 1000' } }) do
            local has = MySQL.scalar.await('SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = ? AND COLUMN_NAME = ?', { 'rsg_dealership_vehicles', c[1] })
            if (tonumber(has) or 0) == 0 then MySQL.query.await('ALTER TABLE rsg_dealership_vehicles ADD COLUMN ' .. c[1] .. ' ' .. c[2]) end
        end
        Dealer.addPlaces()
    end
    local f = MySQL.scalar.await("SELECT value FROM rsg_dealership_state WHERE name = 'funds'")
    funds = tonumber(f) or Config.Import.StartFunds
    if not f then saveFunds() end
    local rows = MySQL.query.await('SELECT model, count FROM rsg_dealership_stock') or {}
    for _, r in ipairs(rows) do stock[r.model] = tonumber(r.count) or 0 end
    for model, e in pairs(catalogue) do
        if stock[model] == nil then
            stock[model] = e.start or 0
            saveStock(model)
        end
    end
    for _, r in ipairs(MySQL.query.await('SELECT id, model, qty, cost, ordered, arrive FROM rsg_dealership_imports') or {}) do
        if catalogue[r.model] then imports[#imports + 1] = { id = r.id, model = r.model, qty = r.qty, cost = r.cost, ordered = r.ordered, arrive = r.arrive } end
    end
    Dealer.findCars()
    Dealer.ready = true
    TriggerEvent('rsg-dealership:server:ready')
end)

---------------------------------------------------------------- prices
-- Retail price right now: the list price rises as the last cars sell, then rsg-economy adds its multipliers, demand and sales tax.
function Dealer.retail(model)
    local e = catalogue[model]
    if not e then return nil end
    local base = e.price
    local have = stock[model] or 0
    if have > 0 and e.max > 0 then base = base * (1 + Config.Import.Scarcity * (1 - math.min(have, e.max) / e.max)) end
    return math.max(1, math.tointeger(Economy.Price('shop', math.floor(base + 0.5), 'veh:' .. model)) or math.floor(base + 0.5))
end

function Dealer.eta(model)
    local best
    for _, o in ipairs(imports) do
        if o.model == model and (not best or o.arrive < best) then best = o.arrive end
    end
    return best and math.max(0, best - os.time()) or nil
end

local function pending(model)
    local n = 0
    for _, o in ipairs(imports) do if o.model == model then n = n + o.qty end end
    return n
end

-- Repair price for the saved health values (1000 = perfect), through rsg-economy as a service.
function Dealer.repairCost(e, b, t)
    local miss = ((1000 - e) + (1000 - b) + (1000 - t)) / 3000
    if miss <= 0.005 then return 0 end
    local c = math.max(1, math.floor(Config.Damage.RepairCost * miss + 0.5))
    return math.max(1, math.floor((tonumber(Economy.Price('service', c)) or c) + 0.5))
end

---------------------------------------------------------------- imports
-- Puts a shipment on its way. minutes: travel time (default from the catalogue, with luck and delays). cost is taken from the funds by the caller.
function Dealer.order(model, qty, minutes, cost)
    local e = catalogue[model]
    qty = math.tointeger(qty)
    if not e or not qty or qty < 1 then return false end
    qty = math.min(qty, e.max)
    local delayed = false
    if not minutes then
        minutes = e.lead * (0.8 + math.random() * 0.4)
        if math.random() < Config.Import.DelayChance then minutes = minutes * (1 + Config.Import.DelayFactor) delayed = true end
    end
    local now = os.time()
    local arrive = now + math.max(60, math.floor(minutes * 60))
    cost = math.max(0, math.tointeger(cost) or 0)
    local id = MySQL.insert.await('INSERT INTO rsg_dealership_imports (model, qty, cost, ordered, arrive) VALUES (?, ?, ?, ?, ?)', { model, qty, cost, now, arrive })
    if not id then return false end
    imports[#imports + 1] = { id = id, model = model, qty = qty, cost = cost, ordered = now, arrive = arrive }
    Dealer.log('import', 'ordered', nil, 'Import ordered', 'info', {
        { name = 'Model', value = e.label }, { name = 'Quantity', value = tostring(qty) }, { name = 'Cost', value = '$' .. cost },
        { name = 'Arrives in', value = ('%d min%s'):format(math.floor((arrive - now) / 60), delayed and ' (held up)' or '') } })
    return true, arrive
end

local function arrivals()
    local now, keep = os.time(), {}
    for _, o in ipairs(imports) do
        if o.arrive <= now then
            Dealer.setStock(o.model, (stock[o.model] or 0) + o.qty)
            MySQL.update('DELETE FROM rsg_dealership_imports WHERE id = ?', { o.id })
            Dealer.log('import', 'arrived', nil, 'Shipment arrived', 'success', { { name = 'Model', value = catalogue[o.model].label }, { name = 'Quantity', value = tostring(o.qty) },
                { name = 'Stock now', value = tostring(stock[o.model]) } })
        else
            keep[#keep + 1] = o
        end
    end
    for i = #imports, 1, -1 do imports[i] = nil end
    for i, o in ipairs(keep) do imports[i] = o end
end

-- The import agent: orders what sells and is running low, as far as the funds go.
local function autoImport()
    local cfg = Config.Import
    if not cfg.Enabled or not Dealer.ready then return end
    local sold = {}
    for _, r in ipairs(MySQL.query.await('SELECT model, COUNT(*) AS n FROM rsg_dealership_vehicles WHERE created >= ? GROUP BY model', { os.time() - cfg.DemandDays * 86400 }) or {}) do
        sold[r.model] = tonumber(r.n) or 0
    end
    local options = {}
    for model, e in pairs(catalogue) do
        if e.import ~= false then
            local have = (stock[model] or 0) + pending(model)
            local room = e.max - have
            if room > 0 and have <= math.floor(e.max / 2) then
                options[#options + 1] = { model = model, room = room, score = ((sold[model] or 0) + 1) * room / e.max + math.random() * 0.2 }
            end
        end
    end
    table.sort(options, function(a, b) return a.score > b.score end)
    local placed = 0
    for _, o in ipairs(options) do
        if placed >= cfg.MaxOrdersPerCheck then break end
        local e = catalogue[o.model]
        local each = math.max(1, math.floor(e.price * cfg.CostRate * (1 + (math.random() * 2 - 1) * cfg.CostVariance)))
        local qty = math.min(o.room, math.max(1, math.ceil(o.room / 2)))
        while qty > 0 and each * qty > funds do qty = qty - 1 end
        if qty > 0 then
            Dealer.addFunds(-each * qty)
            if Dealer.order(o.model, qty, nil, each * qty) then placed = placed + 1 else Dealer.addFunds(each * qty) end
        end
    end
end

CreateThread(function()
    while not Dealer.ready do Wait(500) end
    local nextCheck = os.time() + 60
    while true do
        Wait(30000)
        arrivals()
        if os.time() >= nextCheck then
            local ok, err = pcall(autoImport)
            if not ok then print(('[rsg-dealership] import check failed: %s'):format(tostring(err))) end
            nextCheck = os.time() + math.max(1, Config.Import.CheckMinutes) * 60
        end
    end
end)

---------------------------------------------------------------- exports (for garage and other scripts)
exports('GetStock', function(model) return model and (stock[model] or 0) or stock end)
exports('GetFunds', function() return funds end)
exports('Import', function(model, qty, minutes) return (Dealer.order(model, qty, tonumber(minutes))) end)
exports('GetOwnedVehicles', function(citizenid)
    return MySQL.query.await("SELECT id, model, plate, status FROM rsg_dealership_vehicles WHERE citizenid = ? AND status <> 'repossessed'", { tostring(citizenid) }) or {}
end)
