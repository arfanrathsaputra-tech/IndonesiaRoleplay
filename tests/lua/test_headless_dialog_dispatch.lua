package.path = "./tools/?.lua;" .. package.path
local protocol = require("headless_protocol")
local dispatcher = require("headless_dialog_dispatch")

local passed = 0
local function test(name, callback)
    local ok, err = pcall(callback)
    if not ok then
        io.stderr:write("FAIL: " .. name .. ": " .. tostring(err) .. "\n")
        os.exit(1)
    end
    passed = passed + 1
    io.stdout:write("ok - " .. name .. "\n")
end

local function response(frame)
    local id, status, fields = protocol.decode_response(frame)
    assert(id, status)
    return id, status, fields
end

test("dispatches correlated dialog request without altering empty or UTF-8 input", function()
    local captured
    local frame = protocol.encode_request("dlg-1", "dialog", { "32767", "1", "0", "Bandung 雪 | 100%" })
    local result, err = dispatcher.handle(frame, function(id, button, item, input)
        captured = { id, button, item, input }
        return true
    end)
    assert(result, err)
    local id, status, fields = response(result)
    assert(id == "dlg-1" and status == "ok" and fields[1] == "dispatch_invoked")
    assert(captured[1] == 32767 and captured[2] == 1 and captured[3] == 0)
    assert(captured[4] == "Bandung 雪 | 100%")
end)

test("preserves an empty password input", function()
    local captured
    local frame = protocol.encode_request("dlg-empty", "dialog", { "7", "0", "-1", "" })
    local result = dispatcher.handle(frame, function(_, _, _, input)
        captured = input
        return true
    end)
    assert(result and captured == "")
    local id, status = response(result)
    assert(id == "dlg-empty" and status == "ok")
end)

test("rejects wrong command and wrong argument count", function()
    local wrong_command = protocol.encode_request("other", "teleport", {})
    local result = dispatcher.handle(wrong_command, function() error("must not dispatch") end)
    local id, status = response(result)
    assert(id == "other" and status == "err")

    local wrong_count = protocol.encode_request("count", "dialog", { "1", "1" })
    result = dispatcher.handle(wrong_count, function() error("must not dispatch") end)
    id, status = response(result)
    assert(id == "count" and status == "err")
end)

test("rejects invalid dialog id, button and list item", function()
    local cases = {
        { "32768", "1", "0", "" },
        { "1", "2", "0", "" },
        { "1", "1", "2147483648", "" },
        { "1x", "1", "0", "" },
    }
    for index, args in ipairs(cases) do
        local frame = protocol.encode_request("bad-" .. tostring(index), "dialog", args)
        local result = dispatcher.handle(frame, function() error("must not dispatch") end)
        local id, status = response(result)
        assert(id == "bad-" .. tostring(index) and status == "err")
    end
end)

test("contains callback exceptions and explicit rejection", function()
    local frame = protocol.encode_request("throw", "dialog", { "1", "1", "0", "x" })
    local result = dispatcher.handle(frame, function() error("private callback detail") end)
    local id, status, fields = response(result)
    assert(id == "throw" and status == "err" and fields[1] == "dialog dispatch failed")

    frame = protocol.encode_request("reject", "dialog", { "1", "1", "0", "x" })
    result = dispatcher.handle(frame, function() return false end)
    id, status = response(result)
    assert(id == "reject" and status == "err")
end)

test("malformed frames never invoke the callback", function()
    local invoked = false
    local result = dispatcher.handle("IRP1|REQ|bad|dialog|4|1", function()
        invoked = true
    end)
    assert(result == nil and invoked == false)
end)

io.stdout:write("Ran " .. tostring(passed) .. " Lua dialog dispatcher tests\n")
