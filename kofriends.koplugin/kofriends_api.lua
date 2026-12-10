local http = require("socket.http")
local https = require("ssl.https")
local JSON = require("json")
local ltn12 = require("ltn12")
local socketutil = require("socketutil")

local API = {
    url = "https://iljcckuseblgbnhtdqei.supabase.co",
    key = "sb_publishable_g1qJpQWHaCm8T0QEWPuEjg_bjJRy7jh",
}

local plugin_dir = debug.getinfo(1, "S").source:match("^@(.*[/])")
local hostname = assert(API.url:match("^https://([^/]+)$"))
local ca_bundle = "/etc/ssl/certs/ca-certificates.crt"
local ca_file = io.open(ca_bundle, "r")
if ca_file then
    ca_file:close()
else
    ca_bundle = plugin_dir .. "gts-root-r4.pem"
end

local function matchesHostname(cert)
    if not cert then return false end
    local san = (cert:extensions() or {})["2.5.29.17"]
    local wildcard = hostname:gsub("^[^.]+", "*")
    for _, dns in ipairs(san and san.dNSName or {}) do
        dns = dns:lower()
        if dns == hostname or dns == wildcard then return true end
    end
    return false
end

local function verifiedSocket()
    local connection = https.tcp({ verify = "peer", cafile = ca_bundle })()
    local connect = connection.connect
    function connection:connect(host, port)
        if host ~= hostname then return nil, "Unexpected HTTPS host" end
        local connected, err = connect(self, host, port)
        if not connected then return nil, err end
        if not matchesHostname(self.sock:getpeercertificate()) then
            self:close()
            return nil, "HTTPS certificate name mismatch"
        end
        return connected
    end
    return connection
end

function API.request(path, payload, token)
    local body = payload and JSON.encode(payload) or "{}"
    local response = {}
    local headers = {
        apikey = API.key,
        ["content-type"] = "application/json",
        ["content-length"] = tostring(#body),
    }
    if token then headers.authorization = "Bearer " .. token end

    socketutil:set_timeout(2, 5)
    local sink = socketutil.table_sink(response)
    local ok, result, status = pcall(http.request, {
        url = API.url .. path,
        method = "POST",
        redirect = false,
        create = verifiedSocket,
        headers = headers,
        source = ltn12.source.string(body),
        sink = sink,
    })
    socketutil:reset_timeout()
    if not ok or not result then return nil, 0 end
    status = tonumber(status) or 0
    if status < 200 or status >= 300 then
        local decoded, error_body = pcall(JSON.decode, table.concat(response))
        return nil, status, decoded and type(error_body) == "table" and (error_body.error_code or error_body.code) or nil
    end
    if #response == 0 then return true, status end
    local decoded, value = pcall(JSON.decode, table.concat(response))
    if decoded then return value, status end
    return nil, 0
end

return API
