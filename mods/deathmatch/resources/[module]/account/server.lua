local database, privateKey, publicKey
local sessions, methods, managed, attempts = {}, {}, {}, {}
local ready, notices, pendingLogout = {}, {}, {}
local dialogID = 24100
local keyPath = "auto-login.key"
local showMenu

local function notify(player, text)
    if ready[player] then exports.frontend:showTextBox(player, text, 6000)
    else notices[player] = text end
end

addEvent("account:ready", true)
addEventHandler("account:ready", resourceRoot, function()
    if not client or ready[client] then return end
    ready[client] = true
    if notices[client] then notify(client, notices[client]) notices[client] = nil end
end, false)

local function query(sql, ...)
    if not database then return false end
    local handle = dbQuery(database, sql, ...)
    if not handle then return false end
    return dbPoll(handle, -1)
end

local function settings(account)
    local rows = query("SELECT * FROM accounts WHERE id=?", getAccountID(account))
    return rows and rows[1] or nil
end

local function enabled(account)
    local row = settings(account)
    return not row or row.enabled == 1
end

local function rememberedDevice(player, account)
    local row = settings(account)
    if not row or not row.serial then return "None" end
    return row.serial == getPlayerSerial(player) and "This device" or "Another device"
end

local function forget(account, serial)
    return query("UPDATE accounts SET serial=NULL, password=NULL WHERE id=? OR serial=?",
        getAccountID(account), serial or "") ~= false
end

local function remember(player, account, password)
    if not privateKey or not publicKey then return false end
    local encrypted = encodeString("rsa", password, {key=publicKey})
    if not encrypted then return false end
    if query("BEGIN IMMEDIATE") == false then return false end
    local serial = getPlayerSerial(player)
    local ok = forget(account, serial)
        and query("INSERT OR REPLACE INTO accounts (id,enabled,serial,password) VALUES (?,1,?,?)",
            getAccountID(account), serial, encodeString("base64", encrypted)) ~= false
    if ok and query("COMMIT") ~= false then return true end
    query("ROLLBACK")
    return false
end

local function clearSession(player, hide)
    local state = sessions[player]
    sessions[player] = nil
    if state and isTimer(state.timer) then killTimer(state.timer) end
    if state and hide and exports.samp:GetPlayerDialogID(player) == dialogID then
        exports.samp:HidePlayerDialog(player)
    end
end

local function showDialog(player, state, style, title, text, button, cancel)
    clearSession(player)
    state.account = getPlayerAccount(player)
    sessions[player] = state
    state.timer = setTimer(function()
        if sessions[player] == state then clearSession(player, true) end
    end, 120000, 1)
    if not exports.samp:ShowPlayerDialog(player, dialogID, style, title, text, button or "Continue", cancel or "Cancel") then
        clearSession(player)
    end
end

local function input(player, state, step, title, text, secret)
    state.step = step
    showDialog(player, state, secret and 3 or 1, title, text)
end

local function fail(player, message)
    clearSession(player, true)
    notify(player, message)
    showMenu(player)
end

-- Serial limits survive a reconnect; player limits also cover a serial change.
local function rateKeys(player)
    return {player, getPlayerSerial(player)}
end

local function allowed(player)
    local now = getTickCount()
    for _, key in ipairs(rateKeys(player)) do
        local record = attempts[key]
        if record and now < record.blocked then
            notify(player, "Too many failed attempts. Please wait 60 seconds.")
            return false
        end
    end
    return true
end

local function rejected(player)
    local now = getTickCount()
    for _, key in ipairs(rateKeys(player)) do
        local record = attempts[key]
        if not record or now - record.started >= 30000 then
            record = {started=now, count=0, blocked=0}
            attempts[key] = record
        end
        record.count = record.count + 1
        if record.count >= 5 then record.blocked = now + 60000 end
    end
end

local function verify(player, account, password)
    if not allowed(player) then return false end
    if getAccount(getAccountName(account), password) == account then return true end
    rejected(player)
    notify(player, "Incorrect password.")
    return false
end

local function validPassword(password)
    return type(password) == "string" and #password >= 1 and #password <= 30
        and password ~= "*****" and not password:find("%z")
end

local function validName(name)
    return type(name) == "string" and #name >= 1 and #name <= 64
        and not name:find("[%c%s]") and name:lower() ~= "console"
end

local function login(player, account, password)
    if not allowed(player) then return false end
    managed[player] = true
    local ok = logIn(player, account, password)
    managed[player] = nil
    if not ok then
        rejected(player)
        notify(player, "Login failed. Check your credentials or whether the account is in use.")
        return false
    end
    methods[player] = "Password"
    if enabled(account) then
        if remember(player, account, password) then
            notify(player, "Logged in. This device will sign in automatically next time.")
        else
            forget(account, getPlayerSerial(player))
            notify(player, "Logged in, but this device could not be remembered. Use /account to try again.")
        end
    else
        forget(account, getPlayerSerial(player))
        notify(player, "Logged in. Automatic login is disabled.")
    end
    return true
end

local function register(player, name, password)
    if not allowed(player) then return false end
    if not isGuestAccount(getPlayerAccount(player)) then
        notify(player, "Log out before registering another account.")
        return false
    end
    if not validName(name) or not validPassword(password) then
        notify(player, "Use an account name without spaces (1-64 bytes) and a password of 1-30 bytes.")
        return false
    end
    local account = addAccount(name, password)
    if not account then
        rejected(player)
        notify(player, "Registration failed. The name may already be taken.")
        return false
    end
    return login(player, account, password)
end

showMenu = function(player)
    if not isElement(player) or getElementType(player) ~= "player" then return end
    local account = getPlayerAccount(player)
    if isGuestAccount(account) then
        showDialog(player, {step="guest"}, 2, "Account", "Log in\nRegister", "Select", "Close")
    else
        local row = settings(account)
        local status = not enabled(account) and "Off"
            or (row and row.serial == getPlayerSerial(player) and "On - this device" or "On - verify this device")
        showDialog(player, {step="menu"}, 2, "Account",
            "Account information\nAutomatic login: " .. status .. "\nChange password\nLog out", "Select", "Close")
    end
end

addCommandHandler("account", function(player) showMenu(player) end)
-- /login and /logout are MTA built-ins. /register is a conventional script command.
addCommandHandler("register", function(player, _, name, password, extra)
    if not isElement(player) then return end
    clearSession(player, true)
    if not name or not password or extra then
        notify(player, "Usage: /register <account> <password>. Use /account for passwords containing spaces.")
        return
    end
    register(player, name, password)
end)

-- Register before attaching: included resource scripts can start after this file.
addEvent("onPlayerDialogResponse", false)
addEventHandler("onPlayerDialogResponse", resourceRoot, function(player, id, response, item, text)
    if id ~= dialogID then return end
    local state = sessions[player]
    clearSession(player)
    if not state or getPlayerAccount(player) ~= state.account then return end
    if response ~= 1 then
        if state.step == "automatic" then showMenu(player) end
        return
    end
    local account, step = state.account, state.step
    if step == "guest" then
        if item == 0 then
            state.name = getPlayerName(player)
            input(player, state, "loginPassword", "Log in", "Account: " .. state.name .. "\nEnter your password (1-30 bytes).", true)
        elseif item == 1 then
            input(player, state, "name", "Register", "Enter your account name.")
        end
    elseif step == "name" then
        if not validName(text) then return fail(player, "Invalid account name. Use 1-64 bytes without spaces.") end
        state.name = text
        input(player, state, "password", "Account password", "Enter your password (1-30 bytes).", true)
    elseif step == "loginPassword" then
        if not validPassword(text) then return fail(player, "Use a password of 1-30 bytes.") end
        if not allowed(player) then return showMenu(player) end
        local target = getAccount(state.name)
        if target then login(player, target, text)
        else rejected(player) notify(player, "Login failed. Check your credentials or whether the account is in use.") end
        showMenu(player)
    elseif step == "password" then
        if not validPassword(text) then return fail(player, "Use a password of 1-30 bytes.") end
        state.password = text
        input(player, state, "registerConfirm", "Confirm password", "Enter the password again.", true)
    elseif step == "registerConfirm" then
        if text ~= state.password then return fail(player, "The passwords do not match.") end
        register(player, state.name, text)
        state.password = nil
        showMenu(player)
    elseif step == "menu" then
        if item == 0 then
            showDialog(player, {step="information"}, 0, "Account information",
                "Name: " .. getAccountName(account):gsub("{%x%x%x%x%x%x}", "")
                .. "\nAccount ID: " .. getAccountID(account)
                .. "\nLogin method: " .. (methods[player] or "Existing session")
                .. "\nAutomatic login: " .. (enabled(account) and "On" or "Off")
                .. "\nRemembered device: " .. rememberedDevice(player, account), "Back", "Close")
        elseif item == 1 then
            showDialog(player, {step="automatic"}, 5, "Automatic login",
                "Setting\tCurrent state\nRemember this device\t" .. rememberedDevice(player, account)
                .. "\nAutomatic login\t" .. (enabled(account) and "On" or "Off"), "Change", "Back")
        elseif item == 2 then
            input(player, {}, "oldPassword", "Change password", "Enter your current password.", true)
        elseif item == 3 then
            showDialog(player, {step="logout"}, 0, "Log out", "Log out and forget the remembered device?", "Log out")
        end
    elseif step == "information" then
        showMenu(player)
    elseif step == "automatic" then
        if item == 0 then
            input(player, {}, "enable", "Automatic login", "Verify your password to remember this device.", true)
        elseif item == 1 then
            if enabled(account) then
                showDialog(player, {step="disable"}, 0, "Automatic login", "Current state: On\nDisable automatic login and forget the remembered device?", "Disable")
            else
                input(player, {}, "enable", "Automatic login", "Current state: Off\nVerify your password to remember this device.", true)
            end
        end
    elseif step == "disable" then
        if query("INSERT OR REPLACE INTO accounts (id,enabled) VALUES (?,0)", getAccountID(account)) == false then
            notify(player, "The setting could not be saved. Please try again.")
        else notify(player, "Automatic login disabled. The remembered device has been removed.") end
        showMenu(player)
    elseif step == "enable" or step == "oldPassword" then
        if not validPassword(text) then return fail(player, "Invalid password length.") end
        if not verify(player, account, text) then return showMenu(player) end
        if step == "enable" then
            notify(player, remember(player, account, text) and "Automatic login enabled for this device." or "This device could not be remembered.")
            showMenu(player)
        else
            input(player, {}, "newPassword", "New password", "Enter a new password (1-30 bytes).", true)
        end
    elseif step == "newPassword" then
        if not validPassword(text) then return fail(player, "Use a password of 1-30 bytes.") end
        state.password = text
        input(player, state, "changeConfirm", "Confirm password", "Enter the new password again.", true)
    elseif step == "changeConfirm" then
        if text ~= state.password then return fail(player, "The passwords do not match.") end
        state.password = nil
        if not setAccountPassword(account, text) then return fail(player, "The password could not be changed.") end
        if enabled(account) and not remember(player, account, text) then
            forget(account)
            notify(player, "Password changed, but this device could not be remembered. Verify it again in /account.")
        else notify(player, "Password changed successfully.") end
        showMenu(player)
    elseif step == "logout" then
        if not logOut(player) then return fail(player, "Logout failed.") end
        forget(account)
        methods[player] = nil
        notify(player, "Logged out. The remembered device has been removed.")
        showMenu(player)
    end
end, false)

addEventHandler("onPlayerLogin", root, function(_, account)
    local player = source
    clearSession(player, true)
    if managed[player] then return end
    -- Login events can be cancelled by other resources. Inspect the final result.
    setTimer(function()
        if not isElement(player) or getPlayerAccount(player) ~= account then return end
        methods[player] = "Password (native /login)"
        forget(account, getPlayerSerial(player))
        if enabled(account) then
            notify(player, "Use /account to verify your password and remember this device for automatic login.")
        end
    end, 50, 1)
end)

addEventHandler("onPlayerLogout", root, function(account)
    local player = source
    pendingLogout[player] = account
    clearSession(player, true)
    setTimer(function()
        if isElement(player) and isGuestAccount(getPlayerAccount(player)) then
            forget(account)
            methods[player] = nil
        end
        if pendingLogout[player] == account then pendingLogout[player] = nil end
    end, 50, 1)
end)

addEventHandler("onPlayerJoin", root, function()
    local player = source
    if not database or not privateKey or not isGuestAccount(getPlayerAccount(player)) then return end
    local rows = query("SELECT * FROM accounts WHERE serial=? AND enabled=1", getPlayerSerial(player))
    local row = rows and rows[1]
    if not row then return end
    local account = getAccountByID(row.id)
    if not account then query("DELETE FROM accounts WHERE id=?", row.id) return end
    if getAccountPlayer(account) then
        notify(player, "Automatic login unavailable: the account is already in use. Use /account to log in.")
        return
    end
    local encrypted = row.password and decodeString("base64", row.password)
    local password = encrypted and decodeString("rsa", encrypted, {key=privateKey})
    if not password or getAccount(getAccountName(account), password) ~= account then
        forget(account)
        notify(player, "Your saved login has expired. Use /account to log in again.")
        return
    end
    managed[player] = true
    local ok = logIn(player, account, password)
    managed[player] = nil
    if ok then
        methods[player] = "Automatic login"
        notify(player, "Automatically logged in. Use /account to manage your account.")
    else
        notify(player, "Automatic login failed. Use /account to log in.")
    end
end)

addEventHandler("onPlayerQuit", root, function()
    if pendingLogout[source] and isGuestAccount(getPlayerAccount(source)) then forget(pendingLogout[source]) end
    clearSession(source)
    methods[source], managed[source], attempts[source] = nil, nil, nil
    ready[source], notices[source] = nil, nil
    pendingLogout[source] = nil
end)

local function loadKeys()
    local file = fileExists(keyPath) and fileOpen(keyPath, true)
    if file then
        local data = fromJSON(fileRead(file, fileGetSize(file)))
        fileClose(file)
        if type(data) == "table" and data.version == 1 and type(data.private) == "string" and type(data.public) == "string" then
            local private, public = decodeString("base64", data.private), decodeString("base64", data.public)
            local sample = public and encodeString("rsa", "account-key-check", {key=public})
            if private and sample and decodeString("rsa", sample, {key=private}) == "account-key-check" then
                privateKey, publicKey = private, public
                return true
            end
        end
    end
    -- A lost or invalid key revokes every saved credential before replacement.
    if query("UPDATE accounts SET serial=NULL,password=NULL") == false then return false end
    local private, public = generateKeyPair("rsa", {size=2048})
    if not private or not public then return false end
    local data = toJSON({version=1, private=encodeString("base64", private), public=encodeString("base64", public)}, true)
    file = fileCreate(keyPath)
    if not file then return false end
    local size = fileWrite(file, data)
    local flushed = fileFlush(file)
    fileClose(file)
    if size ~= #data or not flushed then return false end
    privateKey, publicKey = private, public
    return true
end

addEventHandler("onResourceStart", resourceRoot, function()
    -- Explicit binding transactions must not nest inside MTA's automatic batch.
    database = dbConnect("sqlite", "accounts.db", "", "", "batch=0")
    if not database or query("CREATE TABLE IF NOT EXISTS accounts (id INTEGER PRIMARY KEY, enabled INTEGER NOT NULL DEFAULT 1, serial TEXT UNIQUE, password TEXT)") == false then
        database = nil
        outputDebugString("account: settings database unavailable; saved login is disabled.", 1)
        return
    end
    query([[CREATE TABLE IF NOT EXISTS phone_scores (
        account_id INTEGER NOT NULL, game TEXT NOT NULL, score INTEGER NOT NULL,
        PRIMARY KEY (game, account_id))]])
    query("CREATE INDEX IF NOT EXISTS phone_score_ranking ON phone_scores(game, score DESC, account_id)")
    if not loadKeys() then outputDebugString("account: encryption key unavailable; saved login is disabled.", 1) end
    setTimer(function()
        local now = getTickCount()
        for key, record in pairs(attempts) do
            if now >= record.blocked and now - record.started >= 90000 then attempts[key] = nil end
        end
    end, 60000, 0)
end)

addEventHandler("onResourceStop", resourceRoot, function()
    for player in pairs(sessions) do clearSession(player, true) end
    privateKey, publicKey = nil, nil
end)

-- Scores use larger-is-better ranking units supplied by the server-side game.
function recordPhoneScore(player, game, score)
    local account = getPlayerAccount(player)
    if not account or isGuestAccount(account) then return false end
    local id = getAccountID(account)
    return query([[INSERT OR REPLACE INTO phone_scores(account_id,game,score)
        SELECT ?,?,? WHERE NOT EXISTS (SELECT 1 FROM phone_scores
        WHERE account_id=? AND game=? AND score>=?)]], id,game,score,id,game,score) ~= false
end

function getPhoneScores(player, game)
    local account = getPlayerAccount(player)
    if not account or isGuestAccount(account) then return false end
    local rows = query("SELECT account_id,score FROM phone_scores WHERE game=? ORDER BY score DESC,account_id LIMIT 10", game)
    local own = query("SELECT score FROM phone_scores WHERE game=? AND account_id=?", game,getAccountID(account))
    if not rows or not own then return false end
    for _,row in ipairs(rows) do
        local owner = getAccountByID(row.account_id)
        row.name = owner and getAccountName(owner) or "Former player"
        row.account_id = nil
    end
    return rows, own[1] and own[1].score
end
