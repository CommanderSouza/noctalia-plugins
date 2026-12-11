-- Generated from conky-forecast/http.luau; run tools/sync-conky-shared.py.
-- SPDX-License-Identifier: GPL-3.0-or-later

local http = {}

function http.encode(value)
  return (value:gsub("[^%w._~-]", function(byte) return string.format("%%%02X", string.byte(byte)) end))
end

function http.get(url, done)
  if not noctalia.http({ url = url, headers = { "Accept: application/json", "User-Agent: ConkyDesk/0.1" } }, function(response)
    local payload = response.ok and noctalia.json.decode(response.body) or nil
    done(type(payload) == "table" and payload or nil, response.status)
  end) then
    done(nil, 0)
  end
end

return http
