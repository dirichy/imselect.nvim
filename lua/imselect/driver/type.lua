---@meta
---@alias Imselect.State boolean|string
---@class Imselect.Driver
---@field ascii_state? Imselect.State State used for ASCII input by the restore helper.
local M = {}
--- Reconcile manual changes, then temporarily enter ASCII; repeat requests must recheck actual state.
function M.temp_ascii() end
--- restore input method state before temp_ascii()
function M.restore() end

--- Alternative to temp_ascii/restore: query and set the driver's opaque state.
---@param done fun(state:Imselect.State?, err:string?) Complete exactly once; may run immediately.
function M.get_state(done) end

---@param state Imselect.State
---@param done fun(err?:string) Complete exactly once after setting the state.
function M.set_state(state, done) end

--- setup driver
---@param opts table
---@return Imselect.Driver
function M.setup(opts) end
return M
