Config = {}

Config.AutoDatabase = true -- create the tables on start (sql/rsg-dealership.sql stays available for a manual import)
Config.Ace = 'rsg.admin'   -- staff: see the Imports tab, /importcar and /dealerfunds

-- Showrooms. coords: where the salesperson stands (about one metre above the floor). heading: the way they face.
-- npc: another ped model for this dealership (optional). bay: where a collected car appears (check it in game: it must be
-- clear road or pavement). Add more entries for more dealerships (they share one stock).
Config.Dealerships = {
    { id = 'pdm', label = 'Premium Deluxe Motorsport', coords = vector3(-56.8, -1096.6, 26.42), heading = 270.0, bay = vector4(-30.82, -1091.53, 26.42, 335.99),
      preview = vector4(-45.84, -1097.06, 26.42, 66.98), -- vector4(x, y, z, heading): where the 3D preview car is shown (default: the delivery bay). Put it on a clear, loaded floor spot.
      blip = { sprite = 225, colour = 3, scale = 0.8 } },
}
-- Car pictures. {model} is replaced by the model name. The default is the FiveM docs thumbnail set; to use your own
-- files put them in html/img/<model>.webp and use 'nui://rsg-dealership/html/img/{model}.webp'. A vehicle can also
-- have its own `image` in Config.Vehicles. A missing picture is simply hidden.
Config.ImageUrl = 'https://docs-backend.fivem.net/vehicles/{model}.webp'

-- The salesperson players talk to, made within Range metres. false for none: the spot itself is then the target.
Config.Npc = { Model = 'ig_siemonyetarian', Scenario = 'WORLD_HUMAN_CLIPBOARD', Range = 50.0 }

Config.UseTarget = true -- use rsg-target on the salesperson (without rsg-target: the E key next to them)
Config.TargetRadius = 1.5 -- only used without a salesperson
Config.InteractDistance = 2.0
Config.MarkerDistance = 10.0
Config.OpenKey = 38 -- E
-- Only drawn when there is no salesperson and rsg-target is not used.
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

-- Custom number plates. Another resource sells them (rsg-mechanic); the rules for the text are here.
-- Letters, digits and spaces only. Two plates that differ only in their spaces count as the same plate.
Config.Plates = {
    Min = 2, Max = 8,   -- characters; the game shows 8 at most
    KeepDays = 30,      -- the old plate stays reserved for the car this long, and the police still find the car by it
    -- Plates of job vehicles: refused when three or four digits follow, so nobody drives around with a copy.
    Reserved = { 'LSPD', 'LSFD', 'EMS', 'MECH', 'TOW', 'CAB', 'BINS', 'PIZZ', 'NEWS', 'PHRM', 'GRUP', 'BOBC', 'HOME', 'DIVE', 'FISH', 'TOUR',
        'WASH', 'SMOKE', 'CRGO', 'ARM', 'BAR', 'SUP', 'LAB', 'RACE', 'MEET', 'KC' },
    -- Refused anywhere in a plate. Digits that look like letters count as those letters (0 O, 1 I, 3 E, 4 A, 5 S).
    Blocked = { 'LSPD', 'LSFD', 'POLICE', 'SHERIFF', 'PREVIEW', 'CARMEET', 'AMAIL', 'NIGG', 'FAGG', 'NAZI', 'HITLER', 'KKK' },
}

-- Players selling or giving their own car to another player. The car has to be paid off and stand next to both of them.
Config.PlayerSales = {
    Enabled = true,
    Command = 'sellcar', -- also without rsg-target; false for none
    Distance = 6.0,      -- metres from the car, for both players
    MaxPrice = 5000000,
    OfferSeconds = 45,   -- how long the other player has to answer
    Cooldown = 10,       -- seconds between two offers of one player
    BankFee = true,      -- the transfer fee of rsg-economy when the buyer pays from the bank (there is none for cash)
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
    -- Cars from the game updates of 2023 to 2026. They are part of the game, so there is nothing to download, but a game that is too old does
    -- not have them: the showroom then leaves them out for that player.
    { model = 'minimus',    label = 'Annis Minimus',            class = 'sedan',   price = 14500,   max = 6, start = 4, lead = 75,  type = 'automobile' },
    { model = 'woodlander', label = 'Karin Woodlander',         class = 'suv',     price = 19500,   max = 5, start = 3, lead = 90,  type = 'automobile' },
    { model = 'hardy',      label = 'Annis Hardy',              class = 'sedan',   price = 26000,   max = 5, start = 3, lead = 105, type = 'automobile' },
    { model = 'vivanite',   label = 'Karin Vivanite',           class = 'suv',     price = 36000,   max = 4, start = 3, lead = 135, type = 'automobile' },
    { model = 'keitora',    label = 'Shitzu Keitora',           class = 'pickup',  price = 8500,    max = 6, start = 4, lead = 60,  type = 'automobile' },
    { model = 'laufer',     label = 'Benefactor Laufer',        class = 'van',     price = 22000,   max = 4, start = 3, lead = 100, type = 'automobile' },
    { model = 'l352',       label = 'Declasse Walton L35',      class = 'pickup',  price = 17500,   max = 5, start = 3, lead = 90,  type = 'automobile' },
    { model = 'everon3',    label = 'Karin Everon RS',          class = 'pickup',  price = 64000,   max = 3, start = 2, lead = 240, type = 'automobile' },
    { model = 'sentinel6',  label = 'Ubermacht Sentinel XS4',   class = 'sedan',   price = 48000,   max = 3, start = 2, lead = 195, type = 'automobile' },
    { model = 'merula',     label = 'Albany Merula',            class = 'sedan',   price = 56000,   max = 3, start = 2, lead = 220, type = 'automobile' },
    { model = 'estride',    label = 'Ocelot E-Stride',          class = 'suv',     price = 72000,   max = 3, start = 2, lead = 260, type = 'automobile' },
    { model = 'warden',     label = 'Gallivanter Warden',       class = 'suv',     price = 84000,   max = 3, start = 2, lead = 300, type = 'automobile' },
    { model = 'tampa4',     label = 'Declasse Tampa GT',        class = 'muscle',  price = 58000,   max = 3, start = 2, lead = 225, type = 'automobile' },
    { model = 'sentinel5',  label = 'Ubermacht Sentinel GTS',   class = 'sport',   price = 78000,   max = 3, start = 2, lead = 280, type = 'automobile' },
    { model = 'rapidgt4',   label = 'Dewbauchee Rapid GT X',    class = 'sport',   price = 98000,   max = 2, start = 2, lead = 360, type = 'automobile' },
    { model = 'cartuccia',  label = 'Grotti Cartuccia GT',      class = 'sport',   price = 125000,  max = 2, start = 2, lead = 480, type = 'automobile' },
    { model = 'astrale',    label = 'Pfister Astrale',          class = 'classic', price = 88000,   max = 2, start = 2, lead = 330, type = 'automobile' },
    { model = 'gt750',      label = 'Grotti GT750',             class = 'classic', price = 105000,  max = 2, start = 2, lead = 400, type = 'automobile' },
    { model = 'itali2',     label = 'Grotti Itali Classic',     class = 'classic', price = 135000,  max = 2, start = 2, lead = 500, type = 'automobile' },
    { model = 'cheetah3',   label = 'Grotti Cheetah Classic',   class = 'classic', price = 145000,  max = 2, start = 2, lead = 540, type = 'automobile' },
    -- Supercars: one in the showroom at a time. The next one is only ordered after a sale and takes 10 to 20 hours.
    { model = 'suzume',     label = 'Overflod Suzume',          class = 'super',   price = 150000,  max = 1, start = 1, lead = 600, type = 'automobile' },
    { model = 'xtreme',     label = 'Pfister X-treme',          class = 'super',   price = 190000,  max = 1, start = 1, lead = 700, type = 'automobile' },
    { model = 'fmj2',       label = 'Vapid FMJ MK V',           class = 'super',   price = 230000,  max = 1, start = 1, lead = 800, type = 'automobile' },
    { model = 'luiva',      label = 'Progen Luiva',             class = 'super',   price = 280000,  max = 1, start = 1, lead = 900, type = 'automobile' },
    { model = 'lrcgt',      label = 'Benefactor LRC GT',        class = 'super',   price = 330000,  max = 1, start = 1, lead = 1000, type = 'automobile' },
    { model = 'horus',      label = 'Pegassi Horus',            class = 'super',   price = 365000,  max = 1, start = 1, lead = 1100, type = 'automobile' },
    { model = 'velenogt',   label = 'Grotti Veleno GT',         class = 'super',   price = 400000,  max = 1, start = 1, lead = 1200, type = 'automobile' },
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
Config.LogPlayerSales = true  -- cars sold or given by one player to another
Config.LogPayments = true     -- instalments, missed payments and repossessions
Config.LogImports = true
Config.LogImpound = true      -- cars that went to the impound lot because they were wrecked or lost
Config.LogAlert = 50000       -- sales of this much or more get the alert level
