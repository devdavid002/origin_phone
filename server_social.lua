local ESX, rpc, numberOf, srcOf = Phone.ESX, Phone.rpc, Phone.numberOf, Phone.srcOf
local trim, digits, notify = Phone.trim, Phone.digits, Phone.notify
local cool = {}

CreateThread(function()
    MySQL.query.await([[
        CREATE TABLE IF NOT EXISTS origin_phone_logins (
            number VARCHAR(20) NOT NULL,
            app VARCHAR(10) NOT NULL,
            account_id INT NOT NULL,
            PRIMARY KEY (number, app),
            INDEX (app, account_id)
        ) DEFAULT CHARSET=utf8mb4
    ]])
    MySQL.query.await([[
        CREATE TABLE IF NOT EXISTS origin_phone_social (
            id INT AUTO_INCREMENT PRIMARY KEY,
            username VARCHAR(20) NOT NULL UNIQUE,
            name VARCHAR(40) NOT NULL,
            password VARCHAR(20) NOT NULL,
            avatar VARCHAR(400) NULL,
            bio VARCHAR(120) NULL,
            created_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP
        ) DEFAULT CHARSET=utf8mb4
    ]])
    MySQL.query.await([[
        CREATE TABLE IF NOT EXISTS origin_phone_posts (
            id INT AUTO_INCREMENT PRIMARY KEY,
            account_id INT NOT NULL,
            text VARCHAR(600) NOT NULL,
            image VARCHAR(400) NULL,
            created_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
            INDEX (account_id, id)
        ) DEFAULT CHARSET=utf8mb4
    ]])
    MySQL.query.await([[
        CREATE TABLE IF NOT EXISTS origin_phone_likes (
            post_id INT NOT NULL,
            account_id INT NOT NULL,
            PRIMARY KEY (post_id, account_id)
        ) DEFAULT CHARSET=utf8mb4
    ]])
    MySQL.query.await([[
        CREATE TABLE IF NOT EXISTS origin_phone_comments (
            id INT AUTO_INCREMENT PRIMARY KEY,
            post_id INT NOT NULL,
            account_id INT NOT NULL,
            text VARCHAR(400) NOT NULL,
            created_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
            INDEX (post_id)
        ) DEFAULT CHARSET=utf8mb4
    ]])
    MySQL.query.await([[
        CREATE TABLE IF NOT EXISTS origin_phone_mail_accounts (
            id INT AUTO_INCREMENT PRIMARY KEY,
            address VARCHAR(80) NOT NULL UNIQUE,
            password VARCHAR(20) NOT NULL,
            created_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP
        ) DEFAULT CHARSET=utf8mb4
    ]])
    MySQL.query.await([[
        CREATE TABLE IF NOT EXISTS origin_phone_mails (
            id INT AUTO_INCREMENT PRIMARY KEY,
            sender VARCHAR(80) NOT NULL,
            receiver VARCHAR(80) NOT NULL,
            subject VARCHAR(80) NOT NULL,
            body TEXT NOT NULL,
            image VARCHAR(400) NULL,
            is_read TINYINT(1) NOT NULL DEFAULT 0,
            del_sender TINYINT(1) NOT NULL DEFAULT 0,
            del_receiver TINYINT(1) NOT NULL DEFAULT 0,
            created_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
            INDEX (receiver, id), INDEX (sender, id)
        ) DEFAULT CHARSET=utf8mb4
    ]])
end)

local function hash(pw) return tostring(GetHashKey('origin_phone:' .. tostring(pw))) end

local function shotBase()
    if GetResourceState('origin_screenshot') ~= 'started' then return nil end
    local ok, b = pcall(function() return exports.origin_screenshot:GetBaseUrl() end)
    return ok and b or nil
end

local function validImage(url)
    url = tostring(url or '')
    if url == '' or #url > 400 then return nil end
    for _, h in ipairs(Config.ImageHosts) do if url:sub(1, #h) == h then return url end end
    if Phone.photoBase and url:sub(1, #Phone.photoBase) == Phone.photoBase then return url end
    local sb = shotBase()
    if sb and url:sub(1, #sb) == sb then return url end
    return nil
end
Phone.validImage = validImage

local function cooldown(key, sec)
    local t = cool[key]
    if t and os.time() - t < sec then return false end
    cool[key] = os.time()
    return true
end

local function loginOf(number, app)
    return MySQL.scalar.await('SELECT account_id FROM origin_phone_logins WHERE number = ? AND app = ?', { number, app })
end

local function setLogin(number, app, id)
    if id then
        MySQL.query.await('REPLACE INTO origin_phone_logins (number, app, account_id) VALUES (?, ?, ?)', { number, app, id })
    else
        MySQL.update.await('DELETE FROM origin_phone_logins WHERE number = ? AND app = ?', { number, app })
    end
end

local function notifyAccount(app, id, title, text, appKey, except)
    local rows = MySQL.query.await('SELECT number FROM origin_phone_logins WHERE app = ? AND account_id = ?', { app, id }) or {}
    for _, r in ipairs(rows) do
        local s = srcOf[r.number]
        if s and s ~= except and numberOf[s] == r.number then notify(s, title, text, appKey) end
    end
end

Phone.socialAccount = function(number)
    local id = loginOf(number, 'social')
    if not id then return nil end
    return MySQL.single.await('SELECT id, username, name, avatar, bio FROM origin_phone_social WHERE id = ?', { id })
end

Phone.mailAccount = function(number)
    local id = loginOf(number, 'mail')
    if not id then return nil end
    local a = MySQL.single.await('SELECT id, address FROM origin_phone_mail_accounts WHERE id = ?', { id })
    if a then a.unread = MySQL.scalar.await('SELECT COUNT(*) FROM origin_phone_mails WHERE receiver = ? AND is_read = 0 AND del_receiver = 0', { a.address }) or 0 end
    return a
end

Phone.groupsOf = function(number)
    local rows = MySQL.query.await([[
        SELECT g.id, g.name, g.owner, m.last_read,
            (SELECT COUNT(*) FROM origin_phone_group_members x WHERE x.group_id = g.id) AS members,
            (SELECT message FROM origin_phone_group_messages y WHERE y.group_id = g.id ORDER BY y.id DESC LIMIT 1) AS last,
            (SELECT DATE_FORMAT(created_at, '%Y.%m.%d. %H:%i') FROM origin_phone_group_messages y WHERE y.group_id = g.id ORDER BY y.id DESC LIMIT 1) AS at,
            (SELECT COUNT(*) FROM origin_phone_group_messages y WHERE y.group_id = g.id AND y.id > m.last_read AND y.sender <> ?) AS unread
        FROM origin_phone_group_members m JOIN origin_phone_groups g ON g.id = m.group_id
        WHERE m.number = ? ORDER BY g.id DESC
    ]], { number, number }) or {}
    for _, r in ipairs(rows) do r.last_read = nil end
    return rows
end

local function member(gid, number)
    return MySQL.scalar.await('SELECT 1 FROM origin_phone_group_members WHERE group_id = ? AND number = ?', { gid, number }) ~= nil
end

local function membersOf(gid)
    local out = {}
    for _, r in ipairs(MySQL.query.await('SELECT number FROM origin_phone_group_members WHERE group_id = ?', { gid }) or {}) do out[#out + 1] = r.number end
    return out
end

rpc.groups = function(src) return Phone.groupsOf(numberOf[src]) end

rpc.groupCreate = function(src, d)
    local me = numberOf[src]
    local name = trim(d.name, 40)
    if utf8.len(name) < 2 then return { error = 'Adj nevet a csoportnak.' } end
    local n = MySQL.scalar.await('SELECT COUNT(*) FROM origin_phone_groups WHERE owner = ?', { me }) or 0
    if n >= Config.Groups.maxGroups then return { error = 'Elérted a maximális csoportszámot.' } end
    local list, seen = { me }, { [me] = true }
    for _, v in ipairs(type(d.members) == 'table' and d.members or {}) do
        local num = digits(v)
        if num ~= '' and not seen[num] and #list < Config.Groups.maxMembers and MySQL.scalar.await('SELECT 1 FROM origin_phones WHERE number = ?', { num }) then
            seen[num] = true
            list[#list + 1] = num
        end
    end
    if #list < 2 then return { error = 'Válassz legalább egy tagot.' } end
    local gid = MySQL.insert.await('INSERT INTO origin_phone_groups (name, owner) VALUES (?, ?)', { name, me })
    for _, num in ipairs(list) do MySQL.insert.await('INSERT IGNORE INTO origin_phone_group_members (group_id, number) VALUES (?, ?)', { gid, num }) end
    Phone.groupSend(gid, me, ('%s létrehozta a csoportot.'):format(me), true)
    return { ok = true, id = gid, groups = Phone.groupsOf(me) }
end

rpc.groupThread = function(src, d)
    local me, gid = numberOf[src], tonumber(d.id) or 0
    if not member(gid, me) then return { error = 'Nem vagy tagja a csoportnak.' } end
    local rows = MySQL.query.await("SELECT id, sender, message, DATE_FORMAT(created_at, '%m.%d. %H:%i') AS at FROM origin_phone_group_messages WHERE group_id = ? ORDER BY id DESC LIMIT 80", { gid }) or {}
    local out = {}
    for i = #rows, 1, -1 do out[#out + 1] = rows[i] end
    if rows[1] then MySQL.update('UPDATE origin_phone_group_members SET last_read = ? WHERE group_id = ? AND number = ?', { rows[1].id, gid, me }) end
    local g = MySQL.single.await('SELECT id, name, owner FROM origin_phone_groups WHERE id = ?', { gid })
    g.members = membersOf(gid)
    return { ok = true, group = g, messages = out }
end

Phone.groupSend = function(gid, from, text, system)
    local id = MySQL.insert.await('INSERT INTO origin_phone_group_messages (group_id, sender, message) VALUES (?, ?, ?)', { gid, system and 'rendszer' or from, text })
    local msg = { id = id, group = gid, sender = system and 'rendszer' or from, message = text, at = os.date('%m.%d. %H:%M') }
    for _, num in ipairs(membersOf(gid)) do
        local s = srcOf[num]
        if s and numberOf[s] == num and num ~= from then TriggerClientEvent('origin_phone:groupMessage', s, msg) end
    end
    return msg
end

rpc.groupSend = function(src, d)
    local me, gid = numberOf[src], tonumber(d.id) or 0
    if not member(gid, me) then return { error = 'Nem vagy tagja a csoportnak.' } end
    local text = trim(d.message, Config.MessageLength)
    local img = d.image and validImage(d.image)
    if img then text = 'IMG:' .. img end
    if text == '' then return { error = 'Üres üzenet.' } end
    if not cooldown('g' .. src, 1) then return { error = 'Túl gyorsan küldesz üzeneteket.' } end
    local msg = Phone.groupSend(gid, me, text)
    MySQL.update('UPDATE origin_phone_group_members SET last_read = ? WHERE group_id = ? AND number = ?', { msg.id, gid, me })
    return { ok = true, message = msg }
end

rpc.groupAdd = function(src, d)
    local me, gid, num = numberOf[src], tonumber(d.id) or 0, digits(d.number)
    local g = MySQL.single.await('SELECT owner FROM origin_phone_groups WHERE id = ?', { gid })
    if not g or g.owner ~= me then return { error = 'Csak a csoport létrehozója adhat hozzá tagot.' } end
    if #membersOf(gid) >= Config.Groups.maxMembers then return { error = 'A csoport megtelt.' } end
    if not MySQL.scalar.await('SELECT 1 FROM origin_phones WHERE number = ?', { num }) then return { error = 'Ez a szám nem létezik.' } end
    MySQL.insert.await('INSERT IGNORE INTO origin_phone_group_members (group_id, number) VALUES (?, ?)', { gid, num })
    Phone.groupSend(gid, me, ('%s hozzáadta: %s'):format(me, num), true)
    return rpc.groupThread(src, { id = gid })
end

rpc.groupLeave = function(src, d)
    local me, gid = numberOf[src], tonumber(d.id) or 0
    if not member(gid, me) then return { error = 'Nem vagy tagja.' } end
    MySQL.update.await('DELETE FROM origin_phone_group_members WHERE group_id = ? AND number = ?', { gid, me })
    local left = membersOf(gid)
    if #left == 0 then
        MySQL.update.await('DELETE FROM origin_phone_group_messages WHERE group_id = ?', { gid })
        MySQL.update.await('DELETE FROM origin_phone_groups WHERE id = ?', { gid })
    else
        local g = MySQL.single.await('SELECT owner FROM origin_phone_groups WHERE id = ?', { gid })
        if g and g.owner == me then MySQL.update.await('UPDATE origin_phone_groups SET owner = ? WHERE id = ?', { left[1], gid }) end
        Phone.groupSend(gid, me, ('%s kilépett a csoportból.'):format(me), true)
    end
    return { ok = true, groups = Phone.groupsOf(me) }
end

rpc.sendImage = function(src, d)
    local me, to = numberOf[src], digits(d.number)
    local img = validImage(d.image)
    if not img then return { error = 'Érvénytelen kép.' } end
    if to == '' or to == me then return { error = 'Érvénytelen szám.' } end
    if not MySQL.scalar.await('SELECT 1 FROM origin_phones WHERE number = ?', { to }) then return { error = 'Ez a szám nem létezik.' } end
    if not cooldown('i' .. src, 2) then return { error = 'Túl gyorsan küldesz.' } end
    return { ok = true, message = Phone.deliverMessage(me, to, 'IMG:' .. img) }
end

rpc.shareContact = function(src, d)
    local me = numberOf[src]
    local name = trim(d.name, 40)
    local num = digits(d.number)
    if name == '' or num == '' then return { error = 'Hiányzó névjegy.' } end
    local pos = GetEntityCoords(GetPlayerPed(src))
    local best, bd
    for _, id in ipairs(GetPlayers()) do
        local p = tonumber(id)
        if p ~= src and numberOf[p] then
            local dd = #(GetEntityCoords(GetPlayerPed(p)) - pos)
            if dd <= Config.ShareDistance and (not bd or dd < bd) then best, bd = p, dd end
        end
    end
    if not best then return { error = 'Nincs senki a közeledben telefonnal.' } end
    if not cooldown('v' .. src, 3) then return { error = 'Várj egy kicsit.' } end
    Phone.deliverMessage(me, numberOf[best], ('VCARD:%s|%s'):format(name:gsub('|', ' '), num))
    return { ok = true, message = 'Névjegy elküldve a közeledben lévőnek.' }
end

rpc.photos = function(src)
    return MySQL.query.await("SELECT id, url, DATE_FORMAT(created_at, '%Y.%m.%d. %H:%i') AS at FROM origin_phone_photos WHERE number = ? ORDER BY id DESC LIMIT 120", { numberOf[src] }) or {}
end

rpc.photoDelete = function(src, d)
    MySQL.update.await('DELETE FROM origin_phone_photos WHERE id = ? AND number = ?', { tonumber(d.id) or 0, numberOf[src] })
    return { ok = true, list = rpc.photos(src) }
end

local function savePhoto(src, url)
    local n = numberOf[src]
    if not n then return end
    MySQL.insert.await('INSERT INTO origin_phone_photos (number, url) VALUES (?, ?)', { n, url })
    TriggerClientEvent('origin_phone:photoSaved', src, url)
end

RegisterNetEvent('origin_phone:photoUploaded', function(url)
    local src = source
    if not numberOf[src] or Config.Upload ~= 'discord' then return end
    url = validImage(url)
    if not url or not cooldown('p' .. src, 2) then return end
    savePhoto(src, url)
end)

RegisterNetEvent('origin_phone:originShot', function()
    local src = source
    if Config.Upload ~= 'origin' or not numberOf[src] or not cooldown('p' .. src, 2) then return end
    if GetResourceState('origin_screenshot') ~= 'started' then return notify(src, 'Kamera', 'A képmentés nem elérhető.') end
    exports.origin_screenshot:Capture(src, function(err, url)
        if err then return notify(src, 'Kamera', err) end
        if numberOf[src] then savePhoto(src, url) end
    end)
end)

RegisterNetEvent('origin_phone:uploadTarget', function()
    local src = source
    if not numberOf[src] then return end
    if Config.Upload == 'discord' then
        local hook = GetConvar('origin_phone_webhook', '')
        if hook == '' then return TriggerClientEvent('origin_phone:uploadTarget', src, nil, 'Nincs beállítva képfeltöltő (origin_phone_webhook).') end
        TriggerClientEvent('origin_phone:uploadTarget', src, hook)
    else
        TriggerClientEvent('origin_phone:uploadTarget', src, 'server')
    end
end)

local photoDir = GetResourcePath(GetCurrentResourceName()) .. '/photos/'
Phone.photoBase = nil

CreateThread(function()
    Wait(2000)
    local base = GetConvar('web_baseUrl', '')
    if base ~= '' then Phone.photoBase = 'https://' .. base .. '/' .. GetCurrentResourceName() .. '/photos/' end
end)

RegisterNetEvent('origin_phone:serverShot', function()
    local src = source
    if Config.Upload ~= 'server' or not numberOf[src] or not cooldown('p' .. src, 2) then return end
    if GetResourceState('screenshot-basic') ~= 'started' or not Phone.photoBase then
        return notify(src, 'Kamera', 'A képmentés nem elérhető.')
    end
    local name = ('%d_%d.jpg'):format(os.time(), math.random(1000, 9999))
    exports['screenshot-basic']:requestClientScreenshot(src, { fileName = photoDir .. name, encoding = 'jpg', quality = 0.85 }, function(err)
        if err then return notify(src, 'Kamera', 'Nem sikerült elmenteni a képet.') end
        savePhoto(src, Phone.photoBase .. name)
    end)
end)

SetHttpHandler(function(req, res)
    local name = req.path:match('^/photos/([%w_]+%.jpg)$')
    if not name then res.writeHead(404) return res.send('') end
    local f = io.open(photoDir .. name, 'rb')
    if not f then res.writeHead(404) return res.send('') end
    local data = f:read('*a')
    f:close()
    res.writeHead(200, { ['Content-Type'] = 'image/jpeg', ['Cache-Control'] = 'public, max-age=604800' })
    res.send(data)
end)

local function postsQuery(where, args, me)
    local rows = MySQL.query.await(([[
        SELECT p.id, p.text, p.image, DATE_FORMAT(p.created_at, '%%m.%%d. %%H:%%i') AS at, p.account_id,
            a.username, a.name, a.avatar,
            (SELECT COUNT(*) FROM origin_phone_likes l WHERE l.post_id = p.id) AS likes,
            (SELECT COUNT(*) FROM origin_phone_comments c WHERE c.post_id = p.id) AS comments,
            (SELECT COUNT(*) FROM origin_phone_likes l WHERE l.post_id = p.id AND l.account_id = ?) AS liked
        FROM origin_phone_posts p JOIN origin_phone_social a ON a.id = p.account_id
        %s ORDER BY p.id DESC LIMIT 50
    ]]):format(where), { me or 0, table.unpack(args) }) or {}
    for _, r in ipairs(rows) do
        r.liked = (tonumber(r.liked) or 0) > 0
        r.mine = r.account_id == me
        r.account_id = nil
    end
    return rows
end

local function socialId(src) return loginOf(numberOf[src], 'social') end

rpc.socialRegister = function(src, d)
    local user = tostring(d.username or ''):lower()
    local name = trim(d.name, 40)
    local pw = tostring(d.password or '')
    if not user:match('^[a-z0-9_%.]+$') or #user < 3 or #user > 20 then return { error = 'A felhasználónév 3–20 karakter: kisbetű, szám, pont, aláhúzás.' } end
    if utf8.len(name) < 2 then return { error = 'Add meg a megjelenő neved.' } end
    if #pw < 4 then return { error = 'A jelszó legalább 4 karakter.' } end
    if MySQL.scalar.await('SELECT 1 FROM origin_phone_social WHERE username = ?', { user }) then return { error = 'Ez a felhasználónév foglalt.' } end
    local id = MySQL.insert.await('INSERT INTO origin_phone_social (username, name, password) VALUES (?, ?, ?)', { user, name, hash(pw) })
    setLogin(numberOf[src], 'social', id)
    return { ok = true, account = Phone.socialAccount(numberOf[src]) }
end

rpc.socialLogin = function(src, d)
    local user = tostring(d.username or ''):lower()
    local row = MySQL.single.await('SELECT id, password FROM origin_phone_social WHERE username = ?', { user })
    if not row or row.password ~= hash(d.password) then return { error = 'Hibás felhasználónév vagy jelszó.' } end
    setLogin(numberOf[src], 'social', row.id)
    return { ok = true, account = Phone.socialAccount(numberOf[src]) }
end

rpc.socialLogout = function(src)
    setLogin(numberOf[src], 'social', nil)
    return { ok = true }
end

rpc.socialProfileSave = function(src, d)
    local id = socialId(src)
    if not id then return { error = 'Nem vagy bejelentkezve.' } end
    local name = trim(d.name, 40)
    if utf8.len(name) < 2 then return { error = 'Add meg a megjelenő neved.' } end
    local avatar = d.avatar and validImage(d.avatar) or nil
    MySQL.update.await('UPDATE origin_phone_social SET name = ?, bio = ?, avatar = COALESCE(?, avatar) WHERE id = ?', { name, trim(d.bio, 120), avatar, id })
    return { ok = true, account = Phone.socialAccount(numberOf[src]) }
end

rpc.feed = function(src)
    return postsQuery('', {}, socialId(src))
end

rpc.profile = function(src, d)
    local me = socialId(src)
    local a = MySQL.single.await('SELECT id, username, name, avatar, bio, DATE_FORMAT(created_at, "%Y.%m.%d.") AS since FROM origin_phone_social WHERE username = ?', { tostring(d.username or '') })
    if not a then return { error = 'Nincs ilyen felhasználó.' } end
    a.posts = postsQuery('WHERE p.account_id = ?', { a.id }, me)
    a.count = MySQL.scalar.await('SELECT COUNT(*) FROM origin_phone_posts WHERE account_id = ?', { a.id }) or 0
    a.id = nil
    return a
end

rpc.post = function(src, d)
    local id = socialId(src)
    if not id then return { error = 'Nem vagy bejelentkezve.' } end
    local text = trim(d.text, Config.Social.postLength)
    local img = d.image and validImage(d.image) or nil
    if text == '' and not img then return { error = 'Üres bejegyzés.' } end
    if not cooldown('post' .. id, Config.Social.cooldown) then return { error = 'Várj egy kicsit a következő bejegyzés előtt.' } end
    MySQL.insert.await('INSERT INTO origin_phone_posts (account_id, text, image) VALUES (?, ?, ?)', { id, text, img })
    local a = Phone.socialAccount(numberOf[src])
    for _, pid in ipairs(GetPlayers()) do
        local p = tonumber(pid)
        if p ~= src and numberOf[p] then TriggerClientEvent('origin_phone:notify', p, { title = Config.Social.name, text = ('@%s: %s'):format(a.username, text ~= '' and text or 'képet osztott meg'), app = 'social', quiet = true }) end
    end
    return { ok = true, feed = rpc.feed(src) }
end

rpc.postDelete = function(src, d)
    local id = socialId(src)
    local pid = tonumber(d.id) or 0
    if not id or not MySQL.scalar.await('SELECT 1 FROM origin_phone_posts WHERE id = ? AND account_id = ?', { pid, id }) then return { error = 'Nem a te bejegyzésed.' } end
    MySQL.update.await('DELETE FROM origin_phone_posts WHERE id = ?', { pid })
    MySQL.update.await('DELETE FROM origin_phone_likes WHERE post_id = ?', { pid })
    MySQL.update.await('DELETE FROM origin_phone_comments WHERE post_id = ?', { pid })
    return { ok = true }
end

rpc.like = function(src, d)
    local id = socialId(src)
    local pid = tonumber(d.id) or 0
    if not id then return { error = 'Nem vagy bejelentkezve.' } end
    local author = MySQL.scalar.await('SELECT account_id FROM origin_phone_posts WHERE id = ?', { pid })
    if not author then return { error = 'A bejegyzés már nem létezik.' } end
    local liked
    if MySQL.scalar.await('SELECT 1 FROM origin_phone_likes WHERE post_id = ? AND account_id = ?', { pid, id }) then
        MySQL.update.await('DELETE FROM origin_phone_likes WHERE post_id = ? AND account_id = ?', { pid, id })
        liked = false
    else
        MySQL.insert.await('INSERT IGNORE INTO origin_phone_likes (post_id, account_id) VALUES (?, ?)', { pid, id })
        liked = true
        if author ~= id and cooldown('lk' .. id .. ':' .. pid, 60) then
            local a = Phone.socialAccount(numberOf[src])
            notifyAccount('social', author, Config.Social.name, ('@%s kedvelte a bejegyzésed.'):format(a.username), 'social', src)
        end
    end
    return { ok = true, liked = liked, likes = MySQL.scalar.await('SELECT COUNT(*) FROM origin_phone_likes WHERE post_id = ?', { pid }) }
end

rpc.comments = function(src, d)
    return MySQL.query.await([[
        SELECT c.id, c.text, DATE_FORMAT(c.created_at, '%m.%d. %H:%i') AS at, a.username, a.name, a.avatar
        FROM origin_phone_comments c JOIN origin_phone_social a ON a.id = c.account_id
        WHERE c.post_id = ? ORDER BY c.id ASC LIMIT 100
    ]], { tonumber(d.id) or 0 }) or {}
end

rpc.comment = function(src, d)
    local id = socialId(src)
    local pid = tonumber(d.id) or 0
    if not id then return { error = 'Nem vagy bejelentkezve.' } end
    local text = trim(d.text, Config.Social.commentLength)
    if text == '' then return { error = 'Üres hozzászólás.' } end
    local author = MySQL.scalar.await('SELECT account_id FROM origin_phone_posts WHERE id = ?', { pid })
    if not author then return { error = 'A bejegyzés már nem létezik.' } end
    if not cooldown('c' .. id, 4) then return { error = 'Túl gyorsan írsz.' } end
    MySQL.insert.await('INSERT INTO origin_phone_comments (post_id, account_id, text) VALUES (?, ?, ?)', { pid, id, text })
    if author ~= id then
        local a = Phone.socialAccount(numberOf[src])
        notifyAccount('social', author, Config.Social.name, ('@%s: %s'):format(a.username, text), 'social', src)
    end
    return { ok = true, comments = rpc.comments(src, d) }
end

local function mailOf(src)
    local id = loginOf(numberOf[src], 'mail')
    if not id then return nil end
    return MySQL.scalar.await('SELECT address FROM origin_phone_mail_accounts WHERE id = ?', { id })
end

rpc.mailRegister = function(src, d)
    local user = tostring(d.username or ''):lower()
    local pw = tostring(d.password or '')
    if not user:match('^[a-z0-9_%.]+$') or #user < 3 or #user > 24 then return { error = 'A név 3–24 karakter: kisbetű, szám, pont, aláhúzás.' } end
    if #pw < 4 then return { error = 'A jelszó legalább 4 karakter.' } end
    local address = user .. '@' .. Config.Mail.domain
    if MySQL.scalar.await('SELECT 1 FROM origin_phone_mail_accounts WHERE address = ?', { address }) then return { error = 'Ez a cím foglalt.' } end
    local id = MySQL.insert.await('INSERT INTO origin_phone_mail_accounts (address, password) VALUES (?, ?)', { address, hash(pw) })
    setLogin(numberOf[src], 'mail', id)
    return { ok = true, account = Phone.mailAccount(numberOf[src]) }
end

rpc.mailLogin = function(src, d)
    local address = tostring(d.address or ''):lower()
    if not address:find('@') then address = address .. '@' .. Config.Mail.domain end
    local row = MySQL.single.await('SELECT id, password FROM origin_phone_mail_accounts WHERE address = ?', { address })
    if not row or row.password ~= hash(d.password) then return { error = 'Hibás cím vagy jelszó.' } end
    setLogin(numberOf[src], 'mail', row.id)
    return { ok = true, account = Phone.mailAccount(numberOf[src]) }
end

rpc.mailLogout = function(src)
    setLogin(numberOf[src], 'mail', nil)
    return { ok = true }
end

rpc.mails = function(src, d)
    local me = mailOf(src)
    if not me then return { error = 'Nem vagy bejelentkezve.' } end
    if d.box == 'sent' then
        return MySQL.query.await("SELECT id, receiver AS other, subject, LEFT(body, 80) AS preview, image, 1 AS is_read, DATE_FORMAT(created_at, '%m.%d. %H:%i') AS at FROM origin_phone_mails WHERE sender = ? AND del_sender = 0 ORDER BY id DESC LIMIT 60", { me }) or {}
    end
    return MySQL.query.await("SELECT id, sender AS other, subject, LEFT(body, 80) AS preview, image, is_read, DATE_FORMAT(created_at, '%m.%d. %H:%i') AS at FROM origin_phone_mails WHERE receiver = ? AND del_receiver = 0 ORDER BY id DESC LIMIT 60", { me }) or {}
end

rpc.mail = function(src, d)
    local me = mailOf(src)
    if not me then return { error = 'Nem vagy bejelentkezve.' } end
    local m = MySQL.single.await("SELECT id, sender, receiver, subject, body, image, DATE_FORMAT(created_at, '%Y.%m.%d. %H:%i') AS at FROM origin_phone_mails WHERE id = ? AND (receiver = ? OR sender = ?)", { tonumber(d.id) or 0, me, me })
    if not m then return { error = 'A levél nem található.' } end
    if m.receiver == me then MySQL.update('UPDATE origin_phone_mails SET is_read = 1 WHERE id = ?', { m.id }) end
    return m
end

function Phone.sendMail(from, to, subject, body, image)
    to = tostring(to or ''):lower()
    local id = MySQL.insert.await('INSERT INTO origin_phone_mails (sender, receiver, subject, body, image) VALUES (?, ?, ?, ?, ?)', { from, to, subject, body, image })
    local acc = MySQL.scalar.await('SELECT id FROM origin_phone_mail_accounts WHERE address = ?', { to })
    if acc then notifyAccount('mail', acc, 'Mail – ' .. from, subject, 'mail') end
    return id
end

rpc.mailSend = function(src, d)
    local me = mailOf(src)
    if not me then return { error = 'Nem vagy bejelentkezve.' } end
    local to = tostring(d.to or ''):lower():gsub('%s', '')
    if not to:find('@') then to = to .. '@' .. Config.Mail.domain end
    if not MySQL.scalar.await('SELECT 1 FROM origin_phone_mail_accounts WHERE address = ?', { to }) then return { error = 'Nincs ilyen e-mail cím.' } end
    local subject = trim(d.subject, 80)
    local body = tostring(d.body or ''):sub(1, 3000)
    if subject == '' then subject = '(nincs tárgy)' end
    if body:gsub('%s', '') == '' then return { error = 'Üres levél.' } end
    if not cooldown('m' .. src, 5) then return { error = 'Várj egy kicsit a következő levél előtt.' } end
    Phone.sendMail(me, to, subject, body, d.image and validImage(d.image) or nil)
    return { ok = true }
end

rpc.mailDelete = function(src, d)
    local me = mailOf(src)
    if not me then return { error = 'Nem vagy bejelentkezve.' } end
    local id = tonumber(d.id) or 0
    MySQL.update.await('UPDATE origin_phone_mails SET del_receiver = 1 WHERE id = ? AND receiver = ?', { id, me })
    MySQL.update.await('UPDATE origin_phone_mails SET del_sender = 1 WHERE id = ? AND sender = ?', { id, me })
    return { ok = true }
end

exports('SendMail', function(from, to, subject, body) return Phone.sendMail(tostring(from), tostring(to), tostring(subject), tostring(body)) end)
exports('GetMailAddress', function(src) return numberOf[src] and mailOf(src) or nil end)
