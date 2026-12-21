local ESX, rpc = Phone.ESX, Phone.rpc

rpc.fuelInfo = function(src)
    if not Phone.started('origin_fuel') then return { error = 'A szolgáltatás nem elérhető.' } end
    local x = ESX.GetPlayerFromId(src)
    local ok1, stations = pcall(function() return exports.origin_fuel:GetStations() end)
    local ok2, m = pcall(function() return exports.origin_fuel:GetMember(x.identifier) end)
    local ok3, hist = pcall(function() return exports.origin_fuel:GetHistory(x.identifier, 30) end)
    local ok4, fuels = pcall(function() return exports.origin_fuel:GetFuels() end)
    return { stations = ok1 and stations or {}, member = ok2 and m or nil, history = ok3 and hist or {}, fuels = ok4 and fuels or {}, name = x.getName() }
end
