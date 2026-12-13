-- Lua 5.1/LuaJIT-compatible implementation of the IRP1 local IPC frame.
-- This module is not a RakNet/RPC implementation and is not yet wired to a client.
local M = {}

M.VERSION = "IRP1"
M.MAX_FRAME_BYTES = 16384
M.MAX_FIELD_BYTES = 4096
M.MAX_ARGUMENTS = 64

local function token_ok(value)
    return type(value) == "string"
        and #value >= 1 and #value <= 64
        and string.match(value, "^[A-Za-z][A-Za-z0-9_.%-]*$") ~= nil
end

local function request_id_ok(value)
    return type(value) == "string"
        and #value >= 1 and #value <= 64
        and string.match(value, "^[A-Za-z0-9_%-]+$") ~= nil
end

local function unreserved(byte)
    return (byte >= 48 and byte <= 57)
        or (byte >= 65 and byte <= 90)
        or (byte >= 97 and byte <= 122)
        or byte == 45 or byte == 46 or byte == 95 or byte == 126
end

local function valid_utf8(value)
    local i, n = 1, #value
    while i <= n do
        local a = string.byte(value, i)
        if a == 0 then return false end
        if a <= 0x7F then
            i = i + 1
        elseif a >= 0xC2 and a <= 0xDF then
            local b = string.byte(value, i + 1)
            if not b or b < 0x80 or b > 0xBF then return false end
            i = i + 2
        elseif a == 0xE0 then
            local b, c = string.byte(value, i + 1), string.byte(value, i + 2)
            if not b or not c or b < 0xA0 or b > 0xBF or c < 0x80 or c > 0xBF then return false end
            i = i + 3
        elseif (a >= 0xE1 and a <= 0xEC) or (a >= 0xEE and a <= 0xEF) then
            local b, c = string.byte(value, i + 1), string.byte(value, i + 2)
            if not b or not c or b < 0x80 or b > 0xBF or c < 0x80 or c > 0xBF then return false end
            i = i + 3
        elseif a == 0xED then
            local b, c = string.byte(value, i + 1), string.byte(value, i + 2)
            if not b or not c or b < 0x80 or b > 0x9F or c < 0x80 or c > 0xBF then return false end
            i = i + 3
        elseif a == 0xF0 then
            local b, c, d = string.byte(value, i + 1), string.byte(value, i + 2), string.byte(value, i + 3)
            if not b or not c or not d or b < 0x90 or b > 0xBF or c < 0x80 or c > 0xBF or d < 0x80 or d > 0xBF then return false end
            i = i + 4
        elseif a >= 0xF1 and a <= 0xF3 then
            local b, c, d = string.byte(value, i + 1), string.byte(value, i + 2), string.byte(value, i + 3)
            if not b or not c or not d or b < 0x80 or b > 0xBF or c < 0x80 or c > 0xBF or d < 0x80 or d > 0xBF then return false end
            i = i + 4
        elseif a == 0xF4 then
            local b, c, d = string.byte(value, i + 1), string.byte(value, i + 2), string.byte(value, i + 3)
            if not b or not c or not d or b < 0x80 or b > 0x8F or c < 0x80 or c > 0xBF or d < 0x80 or d > 0xBF then return false end
            i = i + 4
        else
            return false
        end
    end
    return true
end

local function encode_field(value)
    if type(value) ~= "string" then return nil, "field must be text" end
    if #value > M.MAX_FIELD_BYTES then return nil, "field exceeds byte limit" end
    if not valid_utf8(value) then return nil, "field is not valid non-NUL UTF-8" end
    local out = {}
    for i = 1, #value do
        local byte = string.byte(value, i)
        if unreserved(byte) then
            out[#out + 1] = string.char(byte)
        else
            out[#out + 1] = string.format("%%%02X", byte)
        end
    end
    return table.concat(out)
end

local function decode_field(value)
    local out, i = {}, 1
    while i <= #value do
        local byte = string.byte(value, i)
        if byte == 37 then
            local hex = string.sub(value, i + 1, i + 2)
            if #hex ~= 2 or not string.match(hex, "^[0-9A-Fa-f][0-9A-Fa-f]$") then
                return nil, "invalid percent escape"
            end
            out[#out + 1] = string.char(tonumber(hex, 16))
            i = i + 3
        elseif unreserved(byte) then
            out[#out + 1] = string.char(byte)
            i = i + 1
        else
            return nil, "field is not percent-encoded ASCII"
        end
    end
    local decoded = table.concat(out)
    if #decoded > M.MAX_FIELD_BYTES then return nil, "field exceeds byte limit" end
    if not valid_utf8(decoded) then return nil, "field is not valid non-NUL UTF-8" end
    return decoded
end

local function finish(parts)
    local frame = table.concat(parts, "|")
    if #frame > M.MAX_FRAME_BYTES then return nil, "frame exceeds byte limit" end
    return frame
end

local function split_frame(frame, kind)
    if type(frame) ~= "string" then return nil, "frame must be text" end
    if #frame > M.MAX_FRAME_BYTES then return nil, "frame exceeds byte limit" end
    for i = 1, #frame do
        if string.byte(frame, i) > 127 then return nil, "frame must contain ASCII only" end
    end
    local parts, start = {}, 1
    while true do
        local separator = string.find(frame, "|", start, true)
        if not separator then
            parts[#parts + 1] = string.sub(frame, start)
            break
        end
        parts[#parts + 1] = string.sub(frame, start, separator - 1)
        start = separator + 1
    end
    if #parts < 5 or parts[1] ~= M.VERSION or parts[2] ~= kind then
        return nil, "invalid frame header"
    end
    if not request_id_ok(parts[3]) then return nil, "invalid request id" end
    return parts
end

local function parse_count(value)
    if value ~= "0" and not string.match(value, "^[1-9][0-9]*$") then
        return nil, "invalid or non-canonical field count"
    end
    local count = tonumber(value)
    if not count or count > M.MAX_ARGUMENTS then return nil, "field count out of range" end
    return count
end

local function encode(kind, request_id, command_or_status, fields)
    if not request_id_ok(request_id) then return nil, "invalid request id" end
    if not token_ok(command_or_status) then return nil, "invalid command/status token" end
    if type(fields) ~= "table" or #fields > M.MAX_ARGUMENTS then
        return nil, "invalid field list"
    end
    local parts = { M.VERSION, kind, request_id, command_or_status, tostring(#fields) }
    for i = 1, #fields do
        local encoded, err = encode_field(fields[i])
        if not encoded then return nil, err end
        parts[#parts + 1] = encoded
    end
    return finish(parts)
end

local function decode(frame, kind)
    local parts, err = split_frame(frame, kind)
    if not parts then return nil, err end
    if not token_ok(parts[4]) then return nil, "invalid command/status token" end
    local count
    count, err = parse_count(parts[5])
    if not count then return nil, err end
    if #parts ~= 5 + count then return nil, "field count does not match frame" end
    local fields = {}
    for i = 1, count do
        fields[i], err = decode_field(parts[5 + i])
        if fields[i] == nil then return nil, err end
    end
    return parts[3], parts[4], fields
end

function M.encode_request(request_id, command, arguments)
    return encode("REQ", request_id, command, arguments)
end

function M.decode_request(frame)
    return decode(frame, "REQ")
end

function M.encode_response(request_id, status, fields)
    return encode("RES", request_id, status, fields or {})
end

function M.decode_response(frame)
    return decode(frame, "RES")
end

return M
