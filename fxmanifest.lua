fx_version 'cerulean'
game 'gta5'

author 'MGX Team'
description 'catdev-craft - Modern Crafting System with NUI for ESX Legacy'
version '2.0.0'

shared_scripts {
    '@ox_lib/init.lua',
    '@es_extended/imports.lua',
    'config.lua'
}

client_scripts {
    'client.lua'
}

server_scripts {
    '@mysql-async/lib/MySQL.lua',
    'server.lua'
}

-- NUI Files
ui_page 'index.html'

files {
    'index.html',
    'style.css',
    'script.js'
}

dependencies {
    'es_extended',
    'ox_inventory',
    'ox_lib',
    'ox_target'
}