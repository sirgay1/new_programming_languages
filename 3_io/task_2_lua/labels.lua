local function read_path()
    local path = io.read("*l")
    assert(path and path ~= "", "Expected three file paths on stdin")
    return (path:gsub("\r$", ""))
end

local function read_template(path)
    local file = assert(io.open(path, "rb"))
    local template = assert(file:read("*a"))
    assert(file:close())
    return template
end

local function read_recipients(path)
    local file = assert(io.open(path, "rb"))
    local recipients = {}
    for line in file:lines() do
        line = line:gsub("\r$", "")
        local name, city, postcode = line:match("^([^\t]+)\t([^\t]+)\t([0-9]+)$")
        if not (name and name:find("%S") and city:find("%S") and utf8.len(line)) then
            file:close()
            error("Invalid recipient at line " .. (#recipients + 1), 0)
        end
        recipients[#recipients + 1] = { NAME = name, CITY = city, POSTCODE = postcode }
    end
    assert(file:close())
    return recipients
end

local function main()
    local template_path = read_path()
    local recipients_path = read_path()
    local output_path = read_path()
    local template = read_template(template_path)
    local recipients = read_recipients(recipients_path)
    local newline = template:match("\r?\n") or "\n"
    local ends_with_newline = template:sub(-1) == "\n"
    local separator = ends_with_newline and newline or newline .. newline

    local output = assert(io.open(output_path, "wb"))
    for index, recipient in ipairs(recipients) do
        local label = template:gsub("{([A-Z]+)}", recipient)
        if index == 1 then
            io.write(label)
            if not ends_with_newline then io.write(newline) end
        else
            assert(output:write(separator))
        end
        assert(output:write(label))
    end
    assert(output:close())
    print("COUNT " .. #recipients)
end

local ok, message = pcall(main)
if not ok then
    io.stderr:write(message, "\n")
    os.exit(1)
end
