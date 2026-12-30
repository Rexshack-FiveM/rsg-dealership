# rsg-dealership - docs

## Dependencies
rsg-core, oxmysql, and rsg-fuel for fuel (start it first). Uses rsg-economy through `@rsg-core/shared/economy.lua` (works without it).

## Config (`shared/config.lua`)
- `Dealerships`: `coords` and `heading` (salesperson), `npc` (optional ped model), `bay` (vector4 where cars appear), `blip`.
- `HirePurchase`: `Deposits`, `Terms` (`n`, `rate`), `IntervalHours`, `RetryHours`, `MaxMissed`, `MaxAgreements`, `SettleDiscount`.
- `Import`: `Enabled`, `CheckMinutes`, `MaxOrdersPerCheck`, `CostRate`, `CostVariance`, `DelayChance`, `DelayFactor`, `DemandDays`, `StartFunds`, `FundsCap`, `Scarcity`.
- `Collect`: `ReplaceFee` (only without rsg-garages), `WreckMinutes`, `RecoverDistance`, `ReturnDistance`.
- `Vehicles`: `model`, `label`, `class`, `price`, `max`, `start`, `lead` (minutes), `type`, `import = false` to never re-import.
- `Ace` (default `rsg.admin`), `Cooldown`, `Log*`.

## Money
- Retail price = list price x (1 + Scarcity x share sold), then rsg-economy's shop price (multiplier, demand, inclusive sales tax).
- Deposit: cash first, then bank. Instalment: total financed x (1 + rate) / n, rounded up, taken from the bank.
- Sale money, minus sales tax, goes to the dealership funds. Imports cost `price x CostRate` (+/- variance) per car from the funds. With no funds there are no automatic imports.
- Ledger reasons: `shop:dealership`, `shop:dealership_instalment`, `refund:dealership`.

## Hire purchase
`financed` agreements are checked every minute. Only online owners are charged, so offline time never counts. A failed payment retries after `RetryHours`; `MaxMissed` failures repossess the car (spawned vehicle deleted, stock +1). Paying the last instalment makes the car `owned`.

## Stock and imports
Stock only grows when a shipment arrives (checked every 30 s). Every `CheckMinutes` the agent scores cars by recent sales and how empty the shelf is, then orders up to `MaxOrdersPerCheck` models within the funds. Shipments are kept in `rsg_dealership_imports` and survive restarts.

## Collecting
The server spawns the car at the bay with the agreement's plate and state bag `rsg_owner` (citizenid). Returning requires being within `ReturnDistance` of the bay. A lost car goes to the impound lot of rsg-garages. Without that resource it is collected here again for `ReplaceFee`, or free when it was out at a server restart. Locks, fuel and damage are covered below. Only the owner has a key; there is no key sharing.

## Target
A salesperson stands at the `coords` of each dealership, facing `heading`. `Config.Npc` sets the ped `Model`, the `Scenario` and the `Range` in metres within which they are made; `npc` on a dealership gives it another model. They exist only in the player's own game.

With `Config.UseTarget` (default true) and rsg-target running, they have a "Browse cars" option, added again if rsg-target restarts. Without rsg-target, E works next to them. With `Config.Npc = false`, or when the model cannot be loaded, the spot itself is the target (`Config.TargetRadius`), or the marker and E without rsg-target. The server still checks position, so the target is a convenience only.

## Pictures and preview
- `Config.ImageUrl` (default `https://docs-backend.fivem.net/vehicles/{model}.webp`, the FiveM docs thumbnails; players need internet access to see them) or a per-vehicle `image`. For your own pictures use `nui://rsg-dealership/html/img/{model}.webp` and put the files in `html/img/`. A missing picture is hidden.
- Preview: the Preview button spawns a client-only, frozen, non-colliding copy of the car at the dealership's `preview` spot (default: the delivery bay) and orbits a camera around it. It is removed when you go back, close the showroom or the resource stops. Nothing is created on the server. Set `preview = vector4(...)` on the dealership to a clear floor spot.

## Locking, fuel and damage
- `Config.Engine`: `Key`, `AutoStart`, `StopOnExit`. As driver of one of your cars, the key / `/engine` toggles the engine; it refuses with no fuel or a destroyed engine. With `AutoStart = false` a client thread switches the engine off when you get in (only while you are the driver or the seat is empty), and `StopOnExit` switches it off when you leave. Other players' cars are not touched.
- `Config.Lock`: `Key`, `Distance`, `Cooldown`. The server checks the car is one of the player's own (not the state bag) and within range, then sets `SetVehicleDoorsLocked` and the `rsg_locked` state bag. A collected car starts unlocked. Export `HasKey(src, plate)`.
- `Config.Fuel`: `Enabled`, `ShowGauge`. Fuel use, pumps, the gauge and the petrol can are in rsg-fuel; the level (0-100) is the `fuel` state bag (ox_fuel's name), which the dealership saves with the car, restores on collecting and checks before starting the engine. `ShowGauge` shows the "Locked" / "Engine off" text. Without rsg-fuel running, cars use no fuel. Upgrading from 1.4: the `refuel` callback and the Stations and price settings were removed.
- `Config.LogImpound`: logs cars that went to the impound lot because they were wrecked or lost.
- `Config.Damage`: engine, body and petrol tank health and the fuel are read by the server every `Interval` seconds, on return and on resource stop, and stored in `rsg_dealership_vehicles` (`fuel`, `engine`, `body`, `tank`). On collecting, fuel is set and the owner's game applies the health values. Body deformation, tyres, windows and doors are not saved. Repair (My cars tab, car returned) costs up to `RepairCost` x damage share, through rsg-economy as a service.
- Upgrading an existing install: the four columns are added automatically; for a manual upgrade run `ALTER TABLE rsg_dealership_vehicles ADD COLUMN fuel FLOAT NOT NULL DEFAULT 50, ADD COLUMN engine FLOAT NOT NULL DEFAULT 1000, ADD COLUMN body FLOAT NOT NULL DEFAULT 1000, ADD COLUMN tank FLOAT NOT NULL DEFAULT 1000;`.

## Exports (server)
`GetStock(model?)`, `GetFunds()`, `Import(model, qty, minutes?)`, `GetOwnedVehicles(citizenid)`, `HasKey(src, plate)`, `GetSpawnedCar(netId)` (`{ plate, model, label, owner, price, repair }` of a collected car, or `nil`), `StoreCar(src, netId, place?)` (saves the player's own car and puts it away at `garage:<id>`, `home:<id>` or `dealer`; returns the plate, or `nil` and an error key), `SpawnCar(src, plate, vector4, from?)` (brings a put away car of the player out at a spot; with `from` only when it is at that place, `impound` for the lot; returns `true`, or `false` and an error key), `ImpoundCar(netId, reason)` (an empty car goes to the impound lot; reason `wreck`, `lost`, `restart`, `police` or `owner`; the caller checks who may do it; returns plate and label), `RecoverCar(src, plate)` (the same for the owner, when nobody is near), `SendHome(netId)` (an empty car goes back to the dealership, free of charge; returns `true` or `false`), `CheckPlate(netId, text)` and `SetPlate(netId, text)` (custom number plates, see 1.15.0), `FindPlate(text)` (the plate a car has now, for its present or a former plate, or `nil`), `GetPlaced(kind)` (all cars in a `garage` or `home`), `SendToDealer(plate, from)` (a garage that is gone gives its car to the dealership).

A resource that keeps cars has the export `GetPlace(kind, id)`, which returns `{ label, x, y }`. `server/places.lua` asks it for the phone and the showroom.

## Events (server)
`rsg-dealership:server:carSpawned (vehicle, plate)` after a car was collected and prepared. `rsg-dealership:server:carGone (plate)` when a car was repossessed or its owner's character was deleted. `rsg-dealership:server:plateChanged (old plate, new plate, model hash, citizenid)` when a collected car got another plate. `rsg-dealership:server:ready` when the cars are loaded. Clients cannot fire them.

## Callbacks
`state`, `buy`, `payNow`, `settle`, `collect`, `returnCar`, `repair`, `lock`, `admin`, `adminImport`, `adminFunds`. All validate on the server (position, cooldown, stock, limits).

## Tables
`rsg_dealership_state`, `rsg_dealership_stock`, `rsg_dealership_imports`, `rsg_dealership_vehicles`, `rsg_dealership_plates` (former plates).

## Discord log
Channel `dealership`; see the README.

Support: https://buymeacoffee.com/rexshack | https://rexshack.tebex.store

## Changes in 1.5.2
- Deleting a character despawns its cars, returns unsold models to stock and removes its agreements. A car cannot be collected twice at once. Refunds go back to the account that was charged. Removed the unused locale key `instalments`.

## Colour blindness
Good and bad states use a teal and an orange (and a vermillion for solid buttons with white text) instead of green and red, so they stay apart for red-green colour blindness. State is also shown by a sign, symbol, label or position, not by colour alone.

## GiveVehicle export (1.6.0)
`exports['rsg-dealership']:GiveVehicle(src, model, reason)` (server) gives a player a car from the catalogue as an owned car, with a new plate, no payment and no stock used. It returns the plate, or `nil` and an error key (`err_model` when the model is not in `Config.Vehicles`). It is logged to the `dealership` Discord channel at alert level. rsg-casino uses it for the Lucky Wheel's podium car; the player collects it as usual.

## Phone exports (1.7.0)
Two read-only server exports for rsg-phone: `GetCars(citizenid)` returns the character's cars (`id, model, label, plate, status, fuel, health, out, locked, balance, left, nextIn, missed` `where` = `{ kind, id, label }` with kind `out`, `dealer`, `garage`, `home` or `impound`, and the position `x, y` of the car or its garage), and `GetCatalogue()` returns `{ model, label, class, price, stock }` for every model. Neither changes anything.

## Discount coupon (1.8.0)
The server reads the coupon: `bestCoupon(src)` looks at the slots of `Config.Coupon.Item`, takes the highest whole `percent` from 1 to `MaxPercent` (anything else is ignored) and its slot. The price is `ceil(retail * (100 - percent) / 100)`, at least $1, in `state` (shown, with `was` and `coupon` for the screen) and in `buy` (charged, deposit and instalments are worked out from it). The coupon is removed from that slot after the deposit is taken; if it cannot be removed the sale is undone and the deposit refunded, and if saving the agreement fails the coupon is given back. The client never sends a percent. Discord channel `dealership`, event `coupon`, switch `Config.LogCoupon`. New locale key `coupon_off` in all 10 languages.

## Lock key (1.8.1)
`Config.Lock.Key` defaults to `U` (was `L`). FiveM remembers a key a player has already bound, so existing players keep their old key until they rebind it in the key settings.

## Notifications (1.9.0)
Messages to the player now use rsg-core's notification system (needs rsg-core 2.11.0 or newer): each one has a type (info, success, warning or error) and, where it helps, an icon, and players can review them with `/notifications` or silence the quiet ones with `/dnd`. No settings or behaviour changed.

## 1.9.1: fixes

- Saved fuel is applied through `rsg-fuel:SetFuel` when rsg-fuel is running.
- The screen shows the new balance straight after paying an instalment or settling.
- Restarting the resource with the showroom open no longer leaves input held by the closed screen.

## 1.9.2: fixes

- Closing the showroom while a preview car loads no longer leaves the camera on it, and a double click no longer makes two cars.
- The garage list shows the new condition right after a repair or a return.
- The engine check runs four times a second instead of every frame once the engine was started.

## Keys and pages
Key bindings do nothing while another script's page is open, so typing there no longer sets them off. The lock and engine buttons on the rsg-hud vehicle panel still work (rsg-hud 1.2.2 or newer).

## 1.10.0: customs shops
Added the export `GetSpawnedCar` and the two events above, used by rsg-customs.

## 1.10.1: fixes

- An instalment can no longer be taken twice when the automatic collection and the Pay button meet; the second payment is given back.
- The sales tax on a replacement car is only paid when the car was really delivered.

## 1.11.0: garages
New exports `StoreCar` and `SpawnCar`, used by the garages of rsg-housing. A car parked there keeps its fuel and damage.

## 1.12.0: every car has one place
Each car is kept at exactly one place: the dealership, a public garage (rsg-garages 1.0.0), the garage of a home (rsg-housing 1.2.0) or the impound lot. It can only be taken out there. Repairs in the showroom are for cars that are at the dealership.
- With rsg-garages running, a car that is burnt out (`Config.Collect.WreckMinutes`), disappears, or is still outside when the server restarts goes to the impound lot. `ReplaceFee` is then not used.
- Without rsg-garages or rsg-housing the dealership hands out the cars that were kept there, so no car is ever lost.
- Restarting only this resource takes over the cars that are outside.
- Updating: the column `place` is added on the first start. Cars parked at a home stay there; all others are at the dealership. Update rsg-housing at the same time. By hand: `ALTER TABLE rsg_dealership_vehicles ADD COLUMN place VARCHAR(40) NOT NULL DEFAULT 'dealer';`

## 1.13.0: new cars
The catalogue has 27 more cars, from the game updates of 2023 to 2026 (45 in total). Players download nothing, because the cars are part of the game.
- Prices run from $8,500 (Shitzu Keitora) to $400,000 (Grotti Veleno GT). New classes: `pickup`, `van` and `classic`.
- Seven supercars ($150,000 to $400,000) have a stock of one. The next one is ordered after a sale and takes 10 to 20 hours, if the dealership funds can pay for it.
- The newest cars need game build 3889. A player whose game does not have a car does not see it in the showroom.
- On a server that is already running, the new cars get their start stock at the next start. Nothing else in the stock changes.
- The electric cars (Vivanite, E-Stride) use fuel like every other car.
- Start stock is above half of `max`, so the import agent does not spend the funds on the new cars before one is sold.
- `known()` in `client/main.lua` filters the list with `IsModelInCdimage`. The staff Imports tab and the phone still list every car.

## 1.13.1: fixes
A refund (the sale, an instalment or the settlement could not be saved) is no longer lost when the player leaves the server at that moment. Needs rsg-core 2.24.0.

## 1.14.0: car meet
New server export `SendHome(netId)`: puts an empty car back at the dealership, free of charge. rsg-carmeet uses it for cars whose owner left the server.

## 1.14.1: fix
The finance window no longer shows the word "null" when a car is paid in full.

## 1.15.0: custom number plates
A collected car can get another plate, for good. rsg-mechanic 1.3.0 sells them. `CheckPlate(netId, text)` returns the text as it will be written, or `nil` and an error key (`err_vehicle`, `err_plate_text`, `err_plate_blocked`, `err_plate_same`, `err_plate_taken`). `SetPlate(netId, text)` checks again, saves it and returns the new and the old plate. The calling resource decides who may do it and takes the money.
- Rules in `Config.Plates`: length, plates of job vehicles, blocked words, and how long an old plate stays reserved for its car (`KeepDays`).
- A resource that saves something by plate has to follow the event `rsg-dealership:server:plateChanged`. rsg-customs 1.3.2, rsg-inventory 2.21.1 and rsg-anpr 1.0.3 do; update them together with this version.
- New table `rsg_dealership_plates`, made on start.
- Plates shorter than 8 characters are now read correctly after a restart of this resource and by `HasKey`.

## 1.16.0: salesperson
A salesperson replaces the empty target spot and the marker. New settings: `Config.Npc`, and `heading` and `npc` on a dealership. A config from an older version has no `Config.Npc` and keeps the old behaviour.

## 1.17.0: selling and giving cars to other players
`server/transfer.lua` and `client/transfer.lua`. Settings in `Config.PlayerSales`: `Enabled`, `Command` (`sellcar`, false for none), `Distance` (metres from the car, both players), `MaxPrice`, `OfferSeconds`, `Cooldown` (seconds between two offers of one player), `BankFee`. A config from an older version has no `Config.PlayerSales`: the feature is then off.
- Callbacks: `saleInfo(netId)`, `saleOffer(netId, buyer, price)` (price 0 is a gift) and `saleAnswer(offer id, 'bank' | 'cash' | false)`. The server checks ownership, distance, routing bucket, that both players are up and not in cuffs or jail, that the car stands still, is not on show at rsg-carmeet and is paid off. It checks again when the buyer says yes. The buyer pays the price and fee they were shown.
- Cars on hire purchase cannot be sold: the agreement has to be settled first.
- The new owner is written only when the car still belongs to the seller. When that fails, or the seller cannot be paid, the buyer gets the price and the fee back.
- Ledger: `transfer:vehicle_out`, `transfer:vehicle_in` and `transfer:vehicle_back` (neutral), `fee:transfer` (to the treasury), `refund:transfer` (a fee given back).
- New server event `rsg-dealership:server:ownerChanged (plate, new citizenid, old citizenid)`. Clients cannot fire it.
- Everything saved by plate (customs parts, trunk, glovebox, the police watch list) stays with the car. Number plate cameras (rsg-anpr) can show the old owner for up to two minutes.
- Discord channel `dealership`, events `player_sale` and `player_gift`, switch `Config.LogPlayerSales`. A sale of `Config.LogAlert` or more gets the alert level.
- No database changes.
