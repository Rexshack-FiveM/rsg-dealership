Config = {}

Config.AutoDatabase = true -- create the tables on start (sql/rsg-dealership.sql stays available for a manual import)
Config.Ace = 'rsg.admin'   -- staff: see the Imports tab, /importcar and /dealerfunds

-- Showrooms. coords: where players stand to browse. bay: where a collected car appears (check it in game: it must be
-- clear road or pavement). Add more entries for more dealerships (they share one stock).
Config.Dealerships = {
    { id = 'pdm', label = 'Premium Deluxe Motorsport', coords = vector3(-56.8, -1096.6, 26.42), bay = vector4(-30.82, -1091.53, 26.42, 335.99),
      preview = vector4(-45.84, -1097.06, 26.42, 66.98), -- vector4(x, y, z, heading): where the 3D preview car is shown (default: the delivery bay). Put it on a clear, loaded floor spot.
      blip = { sprite = 225, colour = 3, scale = 0.8 } },
}
-- Car pictures. {model} is replaced by the model name. The default is the FiveM docs thumbnail set; to use your own
-- files put them in html/img/<model>.webp and use 'nui://rsg-dealership/html/img/{model}.webp'. A vehicle can also
-- have its own `image` in Config.Vehicles. A missing picture is simply hidden.
Config.ImageUrl = 'https://docs-backend.fivem.net/vehicles/{model}.webp'

Config.UseTarget = true -- use rsg-target instead of the marker and E (falls back to the marker when rsg-target is not running)
Config.TargetRadius = 1.5
Config.InteractDistance = 2.0
Config.MarkerDistance = 10.0
Config.OpenKey = 38 -- E
Config.Marker = { type = 36, size = 0.7, r = 59, g = 130, b = 246, a = 170 }

-- Hire purchase. The deposit is a share of the price, the rest (plus interest) is paid in equal instalments.
-- 100 means paying in full. Instalments are taken from the bank every IntervalHours while the owner is online
-- (time spent offline never counts against them). A failed payment is retried after RetryHours; MaxMissed in a row
-- and the car is repossessed: it goes back into stock and what was paid is kept.
Config.HirePurchase = {
    Deposits = { 10, 20, 30, 50, 100 },
    Terms = { { n = 4, rate = 6 }, { n = 8, rate = 12 }, { n = 12, rate = 18 } }, -- n instalments, rate = % interest on the amount financed
    IntervalHours = 24,
    RetryHours = 6,
    MaxMissed = 3,
    MaxAgreements = 2,   -- hire purchase agreements one character may have at once
    SettleDiscount = 50, -- % of the unpaid interest waived when an agreement is settled early
}

Config.PayDepositFrom = { 'cash', 'bank' }
-- Discount coupon (rsg-inventory item, metadata percent): the best coupon a player holds takes that percent off the price of their next car,
-- then it is used up. The Lucky Wheel in rsg-casino gives them. Item = false turns it off. MaxPercent caps what any coupon can give.
Config.Coupon = { Item = 'vehicle_discount', MaxPercent = 25 }
Config.LogCoupon = true       -- log every coupon that is used

Config.Cooldown = 2000 -- ms between purchases and payments per player

-- Stock and imports. The dealership only has what it has imported. Every CheckMinutes the import agent orders
-- cars that sell well and are running low, paid from the dealership funds. Cars arrive after the lead time.
-- Sales fill the funds; with no funds there are no imports.
Config.Import = {
    Enabled = true,
    CheckMinutes = 10,
    MaxOrdersPerCheck = 1,
    CostRate = 0.70,      -- import cost per car as a share of its price
    CostVariance = 0.10,  -- the cost moves by up to this much either way
    DelayChance = 0.10,   -- chance that a shipment is held up
    DelayFactor = 0.50,   -- how much longer a held-up shipment takes
    DemandDays = 7,       -- sales in this many days decide what is ordered
    StartFunds = 150000,
    FundsCap = 5000000,
    Scarcity = 0.25,      -- price rises by up to this much as the last cars sell
}

-- A collected car is a real vehicle. Leave it somewhere safe or bring it back to the bay and return it.
Config.Collect = {
    ReplaceFee = 750,       -- only without rsg-garages: charged when a lost car (wrecked, left behind) is collected again; a car that was out when the server restarted is free
    WreckMinutes = 2,       -- with rsg-garages: a burnt out car goes to the impound lot after this long
    RecoverDistance = 60.0, -- with rsg-garages: an owner can have an empty car brought to the impound lot when nobody is this close to it
    ReturnDistance = 40.0,  -- metres from the bay to return it
}

-- Catalogue. model is the game model name. price is the retail price. max stock, start stock, lead = import time in
-- minutes, import = false for cars that are never re-imported. type is the game vehicle type for spawning.
Config.Vehicles = {
    { model = 'faggio',    label = 'Pegassi Faggio',     class = 'moped',   price = 3200,   max = 8, start = 4, lead = 45,  type = 'bike' },
    { model = 'sanchez',   label = 'Maibatsu Sanchez',   class = 'offroad', price = 9500,   max = 5, start = 2, lead = 90,  type = 'bike' },
    { model = 'bati',      label = 'Pegassi Bati 801',   class = 'sport',   price = 24000,  max = 4, start = 1, lead = 180, type = 'bike' },
    { model = 'panto',     label = 'Benefactor Panto',   class = 'compact', price = 6500,   max = 8, start = 4, lead = 45,  type = 'automobile' },
    { model = 'blista',    label = 'Dinka Blista',       class = 'compact', price = 8800,   max = 8, start = 4, lead = 60,  type = 'automobile' },
    { model = 'asea',      label = 'Declasse Asea',      class = 'sedan',   price = 10500,  max = 6, start = 3, lead = 60,  type = 'automobile' },
    { model = 'premier',   label = 'Declasse Premier',   class = 'sedan',   price = 13500,  max = 6, start = 3, lead = 75,  type = 'automobile' },
    { model = 'fugitive',  label = 'Cheval Fugitive',    class = 'sedan',   price = 18500,  max = 5, start = 2, lead = 90,  type = 'automobile' },
    { model = 'ruiner',    label = 'Imponte Ruiner',     class = 'muscle',  price = 16500,  max = 5, start = 2, lead = 90,  type = 'automobile' },
    { model = 'dominator', label = 'Vapid Dominator',    class = 'muscle',  price = 34000,  max = 4, start = 1, lead = 150, type = 'automobile' },
    { model = 'sentinel',  label = 'Ubermacht Sentinel', class = 'coupe',   price = 29000,  max = 4, start = 2, lead = 120, type = 'automobile' },
    { model = 'baller',    label = 'Gallivanter Baller', class = 'suv',     price = 38000,  max = 4, start = 1, lead = 150, type = 'automobile' },
    { model = 'cavalcade', label = 'Albany Cavalcade',   class = 'suv',     price = 31000,  max = 4, start = 2, lead = 120, type = 'automobile' },
    { model = 'buffalo',   label = 'Bravado Buffalo',    class = 'sport',   price = 46000,  max = 3, start = 1, lead = 180, type = 'automobile' },
    { model = 'kuruma',    label = 'Karin Kuruma',       class = 'sport',   price = 62000,  max = 3, start = 1, lead = 240, type = 'automobile' },
    { model = 'jackal',    label = 'Ocelot Jackal',      class = 'coupe',   price = 41000,  max = 3, start = 1, lead = 180, type = 'automobile' },
    { model = 'sultan',    label = 'Karin Sultan',       class = 'sport',   price = 52000,  max = 3, start = 1, lead = 210, type = 'automobile' },
    { model = 'comet2',    label = 'Pfister Comet',      class = 'super',   price = 118000, max = 2, start = 0, lead = 480, type = 'automobile' },
}

-- Locking. Only the owner can lock or unlock their car (press the key or use /lock next to it).
Config.Lock = { Key = 'U', Distance = 8.0, Cooldown = 800 }

-- Engine. The engine does not start by itself when you get in: press the key (or use /engine) as the driver.
-- Set AutoStart = true for the normal game behaviour (the key then just turns it off and on).
Config.Engine = { Enabled = true, Key = 'G', AutoStart = false, StopOnExit = true }

-- Fuel use, pumps and the petrol can are in rsg-fuel (start it before this resource). Here: the fuel level (0-100) is saved with the car,
-- an empty car cannot be started, and ShowGauge shows the "Locked" / "Engine off" text while driving (not needed with the rsg-hud car dashboard).
Config.Fuel = { Enabled = true, ShowGauge = false } -- ShowGauge is off because the rsg-hud car dashboard shows locked and engine state

-- Damage is saved to the database every Interval seconds, when a car is returned and when the resource stops, and is
-- restored when the car is collected (also after a server restart). Wrecks are kept at MinEngine so they can be repaired.
-- Visible body deformation is not saved. Repairs are done in the showroom (My cars) when the car is returned.
Config.Damage = { Interval = 30, MinEngine = 250, RepairCost = 1500 }

-- Discord log (rsg-core webhook channel "dealership").
Config.LogSales = true
Config.LogPayments = true     -- instalments, missed payments and repossessions
Config.LogImports = true
Config.LogImpound = true      -- cars that went to the impound lot because they were wrecked or lost
Config.LogAlert = 50000       -- sales of this much or more get the alert level
