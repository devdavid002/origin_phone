Config = {}

Config.Locale = 'en'

Config.GitHub = {
    enabled = true,
    repo = 'devdavid002/origin_phone',
    intervalHours = 6,
    changelogLines = 5,
    notifyAdmins = true,
    adminGroups = { 'admin', 'superadmin' },
}

Config.TestMode = false
Config.TestNumber = '5550000'
Config.TestName = 'Teszt Elek'
Config.TestCommand = 'telteszt'

Config.OpenKey = 'F1'
Config.Inventory = 'auto'
Config.Command = 'phone'
Config.RequireItem = 'phone'
Config.ScanInterval = 10

Config.NumberLength = 7
Config.CallChannelBase = 1000
Config.RingSeconds = 30
Config.RingDistance = 12.0
Config.LockScreen = true

Config.OSName = 'OriginOS 18'
Config.Model = 'Origin Phone 16'
Config.Carrier = 'Origin Mobile'
Config.CityName = 'Los Santos'

Config.Ringtones = {
    { id = 'origin',     label = 'Origin' },
    { id = 'harang',     label = 'Harangjáték' },
    { id = 'hullam',     label = 'Hullám' },
    { id = 'puls',       label = 'Pulzus' },
    { id = 'retro',      label = 'Retró' },
    { id = 'klasszikus', label = 'Klasszikus' },
}

Config.NotifSounds = {
    { id = 'kristaly', label = 'Kristály' },
    { id = 'csepp',    label = 'Csepp' },
    { id = 'harang',   label = 'Harang' },
    { id = 'pop',      label = 'Pop' },
    { id = 'puha',     label = 'Puha' },
}

Config.MaxTransfer = 1000000
Config.UseOriginBank = true
Config.MessageLength = 300

Config.Upload = 'builtin'
Config.ImageHosts = { 'https://cdn.discordapp.com/', 'https://media.discordapp.net/' }

Config.Mail = {
    domain = 'origin.ls',
}

Config.Social = {
    name = 'Csipogó',
    postLength = 280,
    commentLength = 160,
    cooldown = 20,
}

Config.Groups = {
    maxMembers = 20,
    maxGroups = 15,
}

Config.ShareDistance = 3.0

Config.Ads = {
    fee = 150,
    length = 240,
    keepHours = 48,
    cooldown = 300,
}

Config.Services = {
    { key = 'police',    label = 'Rendőrség',  icon = 'shield', jobs = { 'police' } },
    { key = 'ambulance', label = 'Mentők',     icon = 'cross',  jobs = { 'ambulance' } },
    { key = 'mechanic',  label = 'Szerelő',    icon = 'wrench', jobs = { 'mechanic' } },
    { key = 'taxi',      label = 'Taxi',       icon = 'taxi',   jobs = { 'taxi' } },
}

Config.Wallpapers = {
    { id = 'origin', label = 'Origin' },
    { id = 'aurora', label = 'Aurora' },
    { id = 'alkony', label = 'Alkony' },
    { id = 'ocean',  label = 'Óceán' },
    { id = 'grafit', label = 'Grafit' },
    { id = 'paszt',  label = 'Pasztell' },
    { id = 'ios-18' , label = 'IOS 18'},
}

Config.Courier = {
    SimpleMode = false,
    AutoOrders = true,
    MaxOrders = 6,
    IntervalSeconds = 60,
    ExpireMinutes = 15,
    Radius = 6.0,
    PayAccount = 'bank',
    PayBase = 120,
    PayPerMeter = 0.12,
    PayMin = 150,
    PayMax = 450,
    Items = { 'Pizza', 'Csomag', 'Iratok', 'Virágcsokor', 'Elektronika', 'Gyógyszer', 'Kávé', 'Hamburger menü' },
    Pickups = {
        { label = 'Burger Shot, Del Perro',  x = -1183.9, y = -884.1 },
        { label = 'Bean Machine, Vinewood',  x = -628.8,  y = 239.4 },
        { label = '24/7, Strawberry',        x = 25.7,    y = -1347.3 },
        { label = 'LTD, Grove Street',       x = -48.5,   y = -1757.5 },
        { label = "Rob's Liquor, Vespucci",  x = -1223.0, y = -906.0 },
        { label = 'GoPostal, Vinewood',      x = 78.9,    y = 111.9 },
        { label = 'Up-n-Atom, Vinewood',     x = 81.6,    y = 274.0 },
    },
    Dropoffs = {
        { label = 'Forum Drive',             x = -14.3,   y = -1442.0 },
        { label = 'Grove Street',            x = 85.7,    y = -1959.5 },
        { label = 'Vespucci csatornák',      x = -1150.3, y = -1521.3 },
        { label = 'Mirror Park',             x = 1060.6,  y = -378.0 },
        { label = 'Rockford Hills',          x = -817.0,  y = 178.0 },
        { label = 'Pink Cage Motel',         x = 325.2,   y = -229.0 },
        { label = 'Repülőtér',               x = -1037.6, y = -2737.6 },
        { label = 'Del Perro Heights',       x = -1447.0, y = -537.0 },
    },
}

Config.SkipLicenses = { dmv = true, drive = true, drive_bike = true, drive_truck = true }
