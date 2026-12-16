--!strict
-- Точка входа автотестов логики (Lune): lune run tests/init.luau

local process = require("@lune/process")
local runner = require("./tests/runner")

require("./tests/progress.spec")
require("./tests/difficulty.spec")
require("./tests/config.spec")
require("./tests/settings.spec")
require("./tests/tutorial.spec")
require("./tests/van.spec")
require("./tests/museum.spec")

local ok = runner.summary()
process.exit(if ok then 0 else 1)
