-- Isolated IRP1 dialog dispatcher.
-- The injected callback must be the local client's dialog-send API. This module
-- does not implement RakNet/RPC or claim that a remote server received the dialog.
local protocol = require("headless_protocol")
local M = {}

local function parse_integer(value, minimum, maximum)
    if type(value) ~= "string" or not string.match(value, "^%-?%d+$") then
        return nil
    end
    local number = tonumber(value)
    if not number or number ~= math.floor(number) or number < minimum or number > maximum then
        return nil
    end
    return number
end

function M.handle(frame, send_dialog_response)
    if type(send_dialog_response) ~= "function" then
        return nil, "dialog dispatch callback is required"
    end

    local request_id, command, args = protocol.decode_request(frame)
    if not request_id then
        return nil, command or "malformed IRP1 request"
    end

    if command ~= "dialog" then
        return protocol.encode_response(request_id, "err", { "unsupported command" })
    end
    if #args ~= 4 then
        return protocol.encode_response(request_id, "err", { "dialog requires four arguments" })
    end

    local dialog_id = parse_integer(args[1], 0, 32767)
    local button = parse_integer(args[2], 0, 1)
    local list_item = parse_integer(args[3], -1, 2147483647)
    local input_text = args[4]
    if dialog_id == nil or button == nil or list_item == nil then
        return protocol.encode_response(request_id, "err", { "invalid dialog arguments" })
    end

    local ok, dispatch_result = pcall(
        send_dialog_response, dialog_id, button, list_item, input_text
    )
    if not ok or dispatch_result == false then
        return protocol.encode_response(request_id, "err", { "dialog dispatch failed" })
    end

    -- This confirms only that the local callback returned without rejecting.
    -- It is not proof of packet transmission or server-side OnDialogResponse.
    return protocol.encode_response(request_id, "ok", { "dispatch_invoked" })
end

return M
