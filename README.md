# rsg-dealership

Car dealership for the RSG framework (FiveM for GTA V Enhanced). Cars are bought on **hire purchase** (deposit plus instalments) or paid in full, stock is **limited**, and the dealership has to **import** cars to restock.

## Features
- Redesigned NUI: search, class filter, sort and in-stock toggle in the showroom; finance dialog with deposit and term chips and a live cost breakdown; "My cars" cards with plate, payment progress, fuel and condition bars and balance tiles.
- Showroom NUI at the dealership (talk to the salesperson): price, stock, and the arrival time of the next shipment.
- Hire purchase: choose a deposit (10-50%, or pay in full) and a term (4, 8 or 12 instalments with 6-18% interest). Instalments are taken from the bank every 24 hours while you are online.
- Miss 3 in a row and the car is repossessed and goes back into stock; what you paid is kept.
- Pay an instalment early, or settle the agreement with half the remaining interest waived.
- Car pictures (FiveM docs thumbnails by default, or your own files) and a 3D preview: a Preview button shows the car on a display spot with an orbit camera (drag to rotate, scroll to zoom).
- Limited stock. The price rises as the last cars sell.
- Imports: an automatic agent orders cars that sell well and run low, paid from the dealership funds (sales fill the funds). Shipments take time and can be held up. Staff can order imports and change the funds.
- Lock and unlock your car with U (or `/lock`) beside it. Only the owner can.
- Engine key: G or `/engine` starts and stops the engine (it no longer starts by itself; `Config.Engine.AutoStart = true` restores that).
- Fuel: handled by rsg-fuel (start it before this resource). The fuel level is saved with the car, and an empty car cannot be started.
- Damage (engine, body, petrol tank) and fuel are saved and restored on collecting, also after a server restart. Repairs are paid in the showroom.
- New cars, and cars you returned here, are collected at the dealership. A car parked in a garage of rsg-garages or at a home comes out only there. "My cars" shows where each one is.
- Works with rsg-economy (sales tax, price multipliers, demand) and the shared Discord log.

## Target
A salesperson stands in the showroom. With rsg-target running, hold the target key (Left Alt), aim at them and click "Browse cars". Without it, or with `Config.UseTarget = false`, press E next to them. `Config.Npc` changes how they look or removes them. Refuelling is done at pumps with rsg-fuel.

## Install
1. Put `rsg-dealership` in resources, after `rsg-core`, `rsg-economy` and `oxmysql`.
2. `ensure rsg-dealership` in server.cfg.
3. Tables are created automatically. `sql/rsg-dealership.sql` is there for a manual import.
4. Check the salesperson's `coords` and `heading` and the delivery `bay` in `shared/config.lua` in game.

## Staff (ACE `rsg.admin`)
- `/importcar [model] [quantity] [minutes]`: free import order.
- `/dealerfunds [change]`: show or change the dealership funds.
- The Imports tab in the showroom does the same.

## Discord log
Channel `dealership`. Set `set rsg_webhook_dealership "url"` in server.cfg (or the default `rsg_webhook`). Logs sales, instalments, missed instalments, repossessions, import orders and arrivals, and staff funds changes. Cars sold or given by players to each other are logged too. Switches: `Config.LogSales`, `Config.LogPlayerSales`, `Config.LogPayments`, `Config.LogImports`, `Config.LogAlert`.

Languages: en, de, el, es, fr, ja, nl, pl, pt-br, ro.

Support: https://buymeacoffee.com/rexshack | https://rexshack.tebex.store

## GiveVehicle export (1.6.0)
`exports['rsg-dealership']:GiveVehicle(src, model, reason)` (server) gives a player a car from the catalogue as an owned car, with a new plate, no payment and no stock used. It returns the plate, or `nil` and an error key (`err_model` when the model is not in `Config.Vehicles`). It is logged to the `dealership` Discord channel at alert level. rsg-casino uses it for the Lucky Wheel's podium car; the player collects it as usual.

## Phone (1.7.0)
The rsg-phone Vehicles and Dealership apps read your cars, hire purchase balance and stock through the new read-only `GetCars` and `GetCatalogue` exports.

## Discount coupon (1.8.0)
The rsg-inventory item `vehicle_discount` (metadata `percent`, given by the Lucky Wheel in rsg-casino) takes that percentage off the price of the player's next car. The best coupon held is used automatically: the screen shows the discounted price with the list price and the percentage next to it, and one coupon is used up with the purchase (full payment or hire purchase). `Config.Coupon.Item` (false turns it off) and `MaxPercent` (25) limit it; `Config.LogCoupon` logs each use to the `dealership` Discord channel. Untested in game.

## 1.8.1: lock key
The default lock key moved from L to U, because L clashed with other keys players use (chat). Players who already bound a key keep it; change it in the game key settings or with `Config.Lock.Key`.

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

## 1.10.0: customs shops
Works with rsg-customs: what a player pays for in a customs shop is put back on the car every time it is collected. This resource tells it when a car is collected, repossessed or deleted with its character.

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

## 1.13.1: fixes
A refund (the sale, an instalment or the settlement could not be saved) is no longer lost when the player leaves the server at that moment. Needs rsg-core 2.24.0.

## 1.14.0: car meet
New server export `SendHome(netId)`: puts an empty car back at the dealership, free of charge. rsg-carmeet uses it for cars whose owner left the server.

## 1.14.1: fix
The finance window no longer shows the word "null" when a car is paid in full.

## 1.15.0: custom number plates
Mechanics (rsg-mechanic 1.3.0) can give a car a plate with the text its owner wants. The rules for the text are in `Config.Plates`. The new table is made on start. Update rsg-customs, rsg-inventory and rsg-anpr together with this version.

## 1.16.0: salesperson
Players target a salesperson in the showroom instead of an empty spot or a marker.

## 1.17.0: selling and giving cars to other players
A player can sell their own car to another player, or give it away. Stand next to the car, target it and choose "Sell or give this car" (or type `/sellcar`), pick the player and set a price. The other player sees the car, its fuel, condition and price, and says yes or no.
- The car has to be paid off, stand still and be out in the world, with both players next to it.
- The buyer pays from the bank (with the transfer fee of rsg-economy) or in cash (no fee). The seller gets the full price on the same account.
- The car keeps its plate, fuel, damage, customs parts and everything in the trunk and glovebox. From that moment only the new owner has the key.
- Settings: `Config.PlayerSales`. Discord: `Config.LogPlayerSales`.

## License
Copyright (C) 2026 RexShack. Released under the [GNU General Public License v3.0](LICENSE) (GPLv3).
