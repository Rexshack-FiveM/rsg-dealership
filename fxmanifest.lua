fx_version 'cerulean'
game 'gta5'
name 'rsg-dealership'
author 'RexShack'
version '1.17.0'
repository 'https://github.com/Rexshack-FiveM/rsg-dealership'
description 'RSG car dealership for FiveM for GTA V Enhanced: hire purchase, limited stock and imported cars'
shared_scripts { '@rsg-core/shared/locale.lua', '@rsg-core/shared/callback.lua', 'shared/config.lua' }
client_scripts { 'client/main.lua', 'client/vehicle.lua', 'client/preview.lua', 'client/transfer.lua' }
server_scripts { '@oxmysql/lib/MySQL.lua', '@rsg-core/shared/economy.lua', 'server/main.lua', 'server/places.lua', 'server/sales.lua', 'server/vehicles.lua', 'server/plates.lua', 'server/admin.lua', 'server/transfer.lua' }
ui_page 'html/index.html'
files { 'html/*', 'html/img/*', 'locales/*.json' }
dependencies { 'rsg-core', 'oxmysql' }
