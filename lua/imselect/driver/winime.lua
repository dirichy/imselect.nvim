local util = require("imselect.util")
local ffi = require("ffi")
local M = {}
M.ascii_state = false
local user32
local imm32
local kernel32

M.setup = util.once(function()
	if ffi.os ~= "Windows" then
		error("imselect: winime requires native Windows Neovim with LuaJIT")
	end
	ffi.cdef([[
		typedef struct {
			uint32_t cbSize, flags;
			void *hwndActive, *hwndFocus, *hwndCapture;
			void *hwndMenuOwner, *hwndMoveSize, *hwndCaret;
			int32_t rcCaret[4];
		} ImselectGUIThreadInfo;
		uint32_t __stdcall GetLastError(void);
		void *__stdcall GetForegroundWindow(void);
		int __stdcall GetGUIThreadInfo(uint32_t thread, ImselectGUIThreadInfo *info);
		void *__stdcall ImmGetDefaultIMEWnd(void *window);
		intptr_t __stdcall SendMessageTimeoutW(void *window, uint32_t message,
			uintptr_t command, intptr_t value, uint32_t flags, uint32_t timeout,
			uintptr_t *result);
	]])
	user32 = ffi.load("user32")
	imm32 = ffi.load("imm32")
	kernel32 = ffi.load("kernel32")
	return M
end)

local function control(command, value)
	---@class Imselect.GUIThreadInfo: ffi.cdata*
	---@field cbSize number
	---@field hwndActive ffi.cdata*
	---@field hwndFocus ffi.cdata*
	local info = ffi.new("ImselectGUIThreadInfo")
	info.cbSize = assert(ffi.sizeof(info))
	if user32.GetGUIThreadInfo(0, info) == 0 then
		error("imselect: cannot query the foreground GUI thread")
	end
	local window = info.hwndFocus
	if window == nil then
		window = info.hwndActive
	end
	if window == nil then
		error("imselect: no foreground input window")
	end
	local ime = imm32.ImmGetDefaultIMEWnd(window)
	if ime == nil then
		error("imselect: no IME window for the foreground input window")
	end
	local result = ffi.new("uintptr_t[1]")
	-- WM_IME_CONTROL, SMTO_ABORTIFHUNG | SMTO_ERRORONEXIT, 100 ms delivery timeout.
	local before = vim.uv.hrtime()
	local status = user32.SendMessageTimeoutW(ime, 0x0283, command, value or 0, 0x0022, 100, result)
	local last_error = status == 0 and tonumber(kernel32.GetLastError()) or nil
	util.trace("winime.control", {
		command = command,
		value = value,
		status = tonumber(status),
		result = tonumber(result[0]),
		duration_ms = (vim.uv.hrtime() - before) / 1e6,
		last_error = last_error,
		foreground = tostring(user32.GetForegroundWindow()),
		active = tostring(info.hwndActive),
		focus = tostring(info.hwndFocus),
		window = tostring(window),
		ime = tostring(ime),
		info_size = info.cbSize,
	})
	if status == 0 then
		error("imselect: IME control failed or timed out (Windows error " .. last_error .. ")")
	end
	return tonumber(result[0])
end

-- The native call still blocks; completion may run immediately.
function M.get_state(done)
	local ok, result = pcall(function()
		return control(0x0005) ~= 0
	end)
	if not ok then
		return done(nil, tostring(result))
	end
	done(result)
end

function M.set_state(state, done)
	local ok, err = pcall(function()
		control(0x0006, state and 1 or 0)
	end)
	if ok and vim.env.IMSELECT_TRACE then
		-- Distinguish an ineffective write from a state change after the native call.
		M.get_state(function(actual, query_err)
			util.trace("winime.readback", { expected = state, actual = actual, error = query_err })
		end)
	end
	done(not ok and tostring(err) or nil)
end

return M
