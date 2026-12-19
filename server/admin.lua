-- Staff: view stock and shipments, order imports, change the funds. Needs ACE rsg.admin.
local catalogue, stock, fail = Dealer.catalogue, Dealer.stock, Dealer.fail
local core = exports['rsg-core']

local function staff(src) return src == 0 or IsPlayerAceAllowed(src, Config.Ace) end

local function overview()
    local list, ships = {}, {}
    for _, e in ipairs(Config.Vehicles) do list[#list + 1] = { model = e.model, label = e.label, stock = stock[e.model] or 0, max = e.max, price = e.price } end
    for _, o in ipairs(Dealer.imports) do
        ships[#ships + 1] = { id = o.id, model = o.model, label = catalogue[o.model] and catalogue[o.model].label or o.model, qty = o.qty, cost = o.cost, eta = math.max(0, o.arrive - os.time()) }
    end
    table.sort(ships, function(a, b) return a.eta < b.eta end)
    return { ok = true, funds = Dealer.funds(), stock = list, shipments = ships }
end

Callback.register('admin', function(src)
    if not staff(src) then return fail('err_admin') end
    return overview()
end)

-- Staff orders are free: they do not use the dealership funds.
Callback.register('adminImport', function(src, model, qty, minutes)
    if not staff(src) then return fail('err_admin') end
    qty = type(qty) == 'number' and math.tointeger(qty)
    minutes = type(minutes) == 'number' and math.tointeger(minutes) or nil
    if type(model) ~= 'string' or not catalogue[model] or not qty or qty < 1 or qty > 50 or (minutes and (minutes < 1 or minutes > 10080)) then return fail('err_value') end
    if not Dealer.order(model, qty, minutes) then return fail('err_generic') end
    Dealer.log('import', 'staff_order', src, 'Staff import order', 'admin', { { name = 'Model', value = catalogue[model].label }, { name = 'Quantity', value = tostring(qty) } })
    return overview()
end)

Callback.register('adminFunds', function(src, delta)
    if not staff(src) then return fail('err_admin') end
    delta = type(delta) == 'number' and math.tointeger(delta)
    if not delta or delta == 0 or math.abs(delta) > 10000000 then return fail('err_value') end
    local before = Dealer.funds()
    Dealer.addFunds(delta)
    Dealer.log('import', 'funds', src, 'Dealership funds changed', 'admin', { { name = 'Change', value = ('%+d'):format(delta) }, { name = 'From', value = '$' .. before }, { name = 'To', value = '$' .. Dealer.funds() } })
    return overview()
end)

RegisterCommand('importcar', function(src, a)
    if not staff(src) then return end
    local model, qty, minutes = a[1], math.tointeger(tonumber(a[2] or 1)), math.tointeger(tonumber(a[3]))
    local ok = model and catalogue[model] and qty and qty >= 1 and qty <= 50 and Dealer.order(model, qty, minutes)
    local msg = ok and 'OK' or 'Usage: /importcar [model] [quantity] [minutes]'
    if src == 0 then print('[rsg-dealership] ' .. msg) else TriggerClientEvent('rsg-core:client:notify', src, msg) end
end, false)

RegisterCommand('dealerfunds', function(src, a)
    if not staff(src) then return end
    local delta = math.tointeger(tonumber(a[1]))
    if delta and delta ~= 0 and math.abs(delta) <= 10000000 then Dealer.addFunds(delta) end
    local msg = ('Dealership funds: $%d'):format(Dealer.funds())
    if src == 0 then print('[rsg-dealership] ' .. msg) else TriggerClientEvent('rsg-core:client:notify', src, msg) end
end, false)
