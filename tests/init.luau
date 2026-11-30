--!strict
-- Точка входа автотестов логики (Lune): lune run tests/init.luau

local process = require("@lune/process")
local runner = require("./runner")

require("./progress.spec")
require("./difficulty.spec")
require("./config.spec")
require("./settings.spec")

local ok = runner.summary()
process.exit(if ok then 0 else 1)
