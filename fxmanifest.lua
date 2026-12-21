fx_version 'cerulean'
game 'gta5'
lua54 'yes'

name 'origin_phone'
author 'Origin Shop'
description 'OriginOS okostelefon ESX Legacyhez'
version '7.0.0'

shared_scripts {
    'config.lua',
    'locale.lua',
}

client_script 'client.lua'

server_scripts {
    '@oxmysql/lib/MySQL.lua',
    'server.lua',
    'server_social.lua',
    'server_courier.lua',
    'server_fuel.lua',
    'server_version.lua',
    'server_test.lua',
}

ui_page 'html/index.html'

files {
    'html/index.html',
    'html/style.css',
    'html/app.js',
    'html/shot.js',
    'html/wp/*.jpg',
    'html/sounds/*.ogg',
    'html/fonts/*.woff2',
    'html/locales/*.json',
}

dependencies { 'oxmysql', 'es_extended' }
