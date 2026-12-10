local API = require("kofriends_api")
local Cover = require("kofriends_cover")
local Screen = require("device").screen
local ConfirmBox = require("ui/widget/confirmbox")
local DataStorage = require("datastorage")
local InfoMessage = require("ui/widget/infomessage")
local MultiInputDialog = require("ui/widget/multiinputdialog")
local LuaSettings = require("luasettings")
local Menu = require("ui/widget/menu")
local NetworkMgr = require("ui/network/manager")
local SHA = require("ffi/sha2")
local UIManager = require("ui/uimanager")
local WidgetContainer = require("ui/widget/container/widgetcontainer")

local Friends = WidgetContainer:extend{ name = "kofriends" }
local UNAVAILABLE = "Friends is temporarily unavailable. Please try again."

local function notify(text)
    UIManager:show(InfoMessage:new{ text = text })
end

local function form(title, fields, submit)
    local dialog
    dialog = MultiInputDialog:new{
        title = title,
        fields = fields,
        buttons = {{
            { text = "Cancel", id = "close", callback = function() UIManager:close(dialog) end },
            { text = "Continue", callback = function()
                local values = dialog:getFields()
                UIManager:close(dialog)
                submit(unpack(values))
            end },
        }},
    }
    UIManager:show(dialog)
    dialog:onShowKeyboard()
end

function Friends:init()
    self.settings = LuaSettings:open(DataStorage:getSettingsDir() .. "/kofriends.lua")
    self.session = self.settings:readSetting("session")
    self.profile = self.session and self.session.profile
    self.pending = self.settings:readSetting("pending", {})
    self.ui.menu:registerToMainMenu(self)
end

function Friends:save()
    self.settings:saveSetting("session", self.session)
    self.settings:saveSetting("pending", self.pending)
    self.settings:flush()
end

function Friends:setSession(tokens)
    self.session = {
        id = tokens.user.id,
        access = tokens.access_token,
        refresh = tokens.refresh_token,
        profile = self.profile,
    }
    self:save()
end

function Friends:request(path, args)
    if not self.session then return nil, 401 end
    local value, status = API.request(path, args, self.session.access)
    if status ~= 401 then return value, status end
    local tokens, refresh_status = API.request("/auth/v1/token?grant_type=refresh_token", {
        refresh_token = self.session.refresh,
    })
    if not tokens then
        if refresh_status == 400 or refresh_status == 401 then
            self.session = nil
            self.profile = nil
            self:save()
            return nil, 401
        end
        return nil, refresh_status
    end
    self:setSession(tokens)
    return API.request(path, args, self.session.access)
end

function Friends:rpc(name, args)
    return self:request("/rest/v1/rpc/kofriends_" .. name, args)
end

function Friends:loadProfile()
    if not self.profile then
        self.profile = self:rpc("profile")
        if self.profile and self.profile.username and self.session then
            self.session.profile = self.profile
            self:save()
        end
    end
    return self.profile
end

function Friends:signIn()
    form("Sign in or create an account", {
        { hint = "Email" },
        { hint = "Password", text_type = "password" },
    }, function(email, password)
        local credentials = { email = email:match("^%s*(.-)%s*$"), password = password }
        if credentials.email == "" or password == "" then
            notify("Enter your email and password.")
            return
        end
        local tokens, status, code = API.request("/auth/v1/token?grant_type=password", credentials)
        if not tokens and code == "invalid_credentials" then
            tokens, status, code = API.request("/auth/v1/signup", credentials)
            if type(tokens) == "table" and not tokens.access_token then
                if tokens.identities and #tokens.identities == 0 then
                    notify("Sign-in failed. Check your email and password.")
                else
                    notify("Confirm your email, then return to Friends and sign in.")
                end
                return
            end
        end
        if not tokens then
            if code == "email_not_confirmed" then
                notify("Confirm your email, then return to Friends and sign in.")
            elseif code == "weak_password" then
                notify("Choose a stronger password for your account.")
            elseif status == 400 or status == 422 then
                notify("Check your email and password.")
            else
                notify(UNAVAILABLE)
            end
            return
        end
        self.profile = nil
        self.book = nil
        self:setSession(tokens)
        self:open()
    end)
end

function Friends:signOut()
    local success, status = self:request("/auth/v1/logout?scope=local")
    if not success and status ~= 401 then notify(UNAVAILABLE); return end
    self.session = nil
    self.profile = nil
    self.book = nil
    self:save()
    notify("Signed out of Friends on this device.")
    return true
end

function Friends:editUsername(onSaved)
    local profile = self:loadProfile()
    if not profile then notify(UNAVAILABLE); return end
    form("Friends username", {{ hint = "Username", text = profile.username }}, function(username)
        local value, status = self:rpc("profile", { p_username = username })
        if not value then
            notify(status == 400 and "Enter a valid username." or UNAVAILABLE)
            return
        end
        self.profile = value
        self.session.profile = value
        self:save()
        if onSaved then onSaved() else notify("Username saved.") end
    end)
end

function Friends:open()
    if not self.session then self:signIn(); return end
    self:loadProfile()
    self:showFeed()
end

function Friends:showFeed(menu)
    self:flushPrivacy()
    local rows = self:rpc("feed_with_covers")
    local items = {}
    local height = math.floor(math.min(Screen:scaleBySize(72), Screen:getHeight() / 10))
    local width = math.floor(height * Cover.width / Cover.height)
    for _, row in ipairs(rows or {}) do
        local cover = row.cover
        local title = row.title
        local progress = row.progress
        if row.is_self and self.ui.document then
            local local_title, local_progress = self:readingStatus()
            if local_title then
                title, progress = local_title, local_progress
                cover = self:currentCover()
            end
        end
        local status = type(title) == "string"
            and string.format("%s (%d%%)", title, progress) or "No shared status"
        local name = row.username .. (row.is_self and " (you)" or "")
        items[#items + 1] = {
            text = status .. "\n" .. name,
            state = Cover.widget(cover, width, height),
            friend = not row.is_self and row or nil,
            select_enabled = not row.is_self,
        }
    end
    if not rows or #items <= 1 then
        items[#items + 1] = {
            text = rows and "No friends yet. Open Settings to add a friend." or UNAVAILABLE,
            select_enabled = false,
        }
    end
    if menu then
        menu:switchItemTable("Friends", items)
        return
    end
    menu = Menu:new{
        title = "Friends",
        item_table = items,
        items_per_page = 6,
        multilines_forced = true,
        state_w = width + Screen:scaleBySize(12),
        is_popout = false,
        title_bar_left_icon = "appbar.settings",
        onLeftButtonTap = function() self:showSettings(menu) end,
    }
    menu.onMenuChoice = function(_, item)
        UIManager:show(ConfirmBox:new{
            text = "Remove " .. item.friend.username .. " from Friends?",
            ok_callback = function()
                local removed = self:rpc("remove", { p_friend = item.friend.id })
                if not removed then notify(UNAVAILABLE); return end
                self:showFeed(menu)
            end,
        })
    end
    UIManager:show(menu)
end

function Friends:createInvitation()
    local code = self:rpc("invite")
    if not code then notify("Set your Friends username first, or try again when online."); return end
    notify("Friend invitation (expires in 24 hours):\n" .. code)
end

function Friends:acceptInvitation(onAccepted)
    form("Accept a friend invitation", {{ hint = "Invitation code" }}, function(code)
        local accepted, status = self:rpc("accept", { p_code = code:match("^%s*(.-)%s*$") })
        if accepted then onAccepted()
        elseif status == 200 or status == 400 then notify("This invitation is invalid, expired, or already used.")
        else notify(UNAVAILABLE) end
    end)
end

function Friends:bookKey()
    local profile = self:loadProfile()
    if not profile or not profile.book_secret or not self.ui.document then return end
    if self.book then return self.book end
    local file = io.open(self.ui.document.file, "rb")
    if not file then return end
    local digest = SHA.sha256()
    while true do
        local chunk, err = file:read(65536)
        if not chunk then
            file:close()
            if err then return end
            break
        end
        digest(chunk)
    end
    self.book = SHA.hmac(SHA.sha256, profile.book_secret, digest())
    return self.book
end

function Friends:flushPrivacy()
    if not self.session then return false end
    local account = self.session.id
    local queue = self.pending[account]
    while queue and queue[1] do
        if not self:rpc("privacy", queue[1]) then return false end
        table.remove(queue, 1)
        self:save()
    end
    return true
end

function Friends:withdraw(args)
    local id = self.session.id
    self.pending[id] = self.pending[id] or {}
    table.insert(self.pending[id], args)
    self:save()
    if not NetworkMgr:isConnected() or not self:flushPrivacy() then
        notify("Privacy change pending. This device will apply it when it reconnects.")
    else
        notify("Friends privacy updated.")
    end
end

function Friends:setSharing(shared)
    local book = self:bookKey()
    if not book then notify("Open a book and set up your Friends profile first."); return end
    local args = { p_book = book, p_shared = shared }
    if not shared then self:withdraw(args); return end
    if not self:flushPrivacy() or not self:rpc("privacy", args) then notify(UNAVAILABLE); return end
    self:publish()
    notify("This book can now be shared with your friends.")
end

function Friends:readingStatus()
    local reader = self.ui.document.info.has_pages and self.ui.paging or self.ui.rolling
    local progress = reader and reader:getLastPercent()
    local props = self.ui.doc_props
    local title = props and (props.title or props.display_title)
    if type(progress) ~= "number" or progress ~= progress
        or type(title) ~= "string" or title == "" then return end
    return title, math.max(0, math.min(100, math.floor(progress * 100 + 0.5)))
end

function Friends:currentCover()
    if self.cover == nil then
        local ok, cover = pcall(Cover.encode, self.ui.document)
        self.cover = ok and cover or false
    end
    return self.cover or nil
end

function Friends:publish()
    if not self.session or not self.ui.document or not NetworkMgr:isConnected() then return end
    if not self:flushPrivacy() then return end
    local book = self:bookKey()
    if not book then return end
    local preference = self:rpc("book", { p_book = book })
    if type(preference) ~= "table" or preference.paused then return end
    local args = { p_revision = preference.revision }
    if preference.shared then
        local title, progress = self:readingStatus()
        if not title then return end
        args.p_book = book
        args.p_title = title
        args.p_progress = progress
        args.p_cover = self:currentCover()
    end
    self:rpc("publish_cover", args)
end

function Friends:onReaderReady()
    if self.session then self:publish() end
end

function Friends:onPageUpdate()
    if not self.session then return end
    local now = os.time()
    if not self.last_update or now - self.last_update >= 120 then
        self.last_update = now
        self:publish()
    end
end

function Friends:onNetworkConnected()
    if self.ui.document then self:publish() else self:flushPrivacy() end
end

function Friends:onCloseDocument()
    self:publish()
    self.book = nil
    self.cover = nil
end

function Friends:showSettings(feed)
    local settings
    local function close()
        UIManager:close(settings)
    end
    local function refresh()
        close()
        self:showFeed(feed)
    end
    local function bookOpen() return self.ui.document ~= nil end
    local items = {
        { text = "Refresh friends", callback = refresh },
    }
    if self.session then
        items[#items + 1] = { text = "Create friend invitation", callback = function() self:createInvitation() end }
        items[#items + 1] = { text = "Accept friend invitation", callback = function() self:acceptInvitation(refresh) end }
        items[#items + 1] = { text = "Change username", callback = function() self:editUsername(refresh) end }
        items[#items + 1] = { text = "Share this book", select_enabled_func = bookOpen,
            callback = function() self:setSharing(true) end }
        items[#items + 1] = { text = "Make this book private", select_enabled_func = bookOpen,
            callback = function() self:setSharing(false) end }
        items[#items + 1] = { text = "Pause all sharing", callback = function() self:withdraw{ p_paused = true } end }
        items[#items + 1] = { text = "Resume sharing", callback = function()
            if self:flushPrivacy() and self:rpc("privacy", { p_paused = false }) then
                notify("Sharing resumed. Progress will update when you read a shared book.")
            else notify(UNAVAILABLE) end
        end }
        items[#items + 1] = { text = "Sign out", callback = function()
            if self:signOut() then
                close()
                UIManager:close(feed)
            end
        end }
    else
        items[#items + 1] = { text = "Sign in", callback = function()
            close()
            UIManager:close(feed)
            self:signIn()
        end }
    end
    settings = Menu:new{ title = "Friends settings", item_table = items, is_popout = false }
    UIManager:show(settings)
end

function Friends:addToMainMenu(menu)
    menu.kofriends = {
        text = "Friends",
        sorting_hint = "tools",
        callback = function() self:open() end,
    }
end

return Friends
