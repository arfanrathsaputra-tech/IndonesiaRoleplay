package.path = "./tools/?.lua;" .. package.path
local protocol = require("headless_protocol")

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

local function equal(actual, expected)
    assert(actual == expected, "expected " .. tostring(expected) .. ", got " .. tostring(actual))
end

test("golden request frame and delimiter/empty preservation", function()
    local frame, err = protocol.encode_request("req_1", "dialog", { "a|b", "", "100%" })
    assert(frame, err)
    equal(frame, "IRP1|REQ|req_1|dialog|3|a%7Cb||100%25")
    local id, command, args = protocol.decode_request(frame)
    equal(id, "req_1")
    equal(command, "dialog")
    equal(args[1], "a|b")
    equal(args[2], "")
    equal(args[3], "100%")
end)

test("response round trip", function()
    local frame, err = protocol.encode_response("r2", "ok", { "", "done" })
    assert(frame, err)
    local id, status, fields = protocol.decode_response(frame)
    equal(id, "r2")
    equal(status, "ok")
    equal(fields[1], "")
    equal(fields[2], "done")
end)

test("UTF-8 bytes round trip", function()
    local text = "Bandung — Indonesia 雪"
    local frame, err = protocol.encode_request("u1", "dialog", { text, "line\nbreak\r\n" })
    assert(frame, err)
    local _, _, args = protocol.decode_request(frame)
    equal(args[1], text)
    equal(args[2], "line\nbreak\r\n")
end)

test("reject malformed escape and raw delimiter", function()
    local id = protocol.decode_request("IRP1|REQ|x|dialog|1|bad%2")
    equal(id, nil)
    id = protocol.decode_request("IRP1|REQ|x|dialog|1|a|b")
    equal(id, nil)
end)

test("reject invalid UTF-8 and NUL", function()
    local id = protocol.decode_request("IRP1|REQ|x|dialog|1|%FF")
    equal(id, nil)
    id = protocol.decode_request("IRP1|REQ|x|dialog|1|%00")
    equal(id, nil)
    local frame = protocol.encode_request("x", "dialog", { ("before" .. string.char(0) .. "after") })
    equal(frame, nil)
end)

test("reject wrong count, oversized field and invalid token", function()
    local id = protocol.decode_request("IRP1|REQ|x|dialog|2|only-one")
    equal(id, nil)
    local frame = protocol.encode_request("x", "dialog", { string.rep("a", protocol.MAX_FIELD_BYTES + 1) })
    equal(frame, nil)
    frame = protocol.encode_request("x", "bad|token", {})
    equal(frame, nil)
end)

test("reject oversized frame and too many arguments", function()
    local large = string.rep("é", protocol.MAX_FIELD_BYTES / 2)
    local frame = protocol.encode_request("x", "dialog", { large, large })
    equal(frame, nil)
    local args = {}
    for i = 1, protocol.MAX_ARGUMENTS + 1 do args[i] = "" end
    frame = protocol.encode_request("x", "dialog", args)
    equal(frame, nil)
end)

io.stdout:write("Ran " .. tostring(passed) .. " Lua protocol tests\n")
