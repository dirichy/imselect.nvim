-- A protocol peer for transport lifecycle tests; never calls Windows input APIs.
io.stdout:setvbuf("no")
io.stdout:write("READY\n")
while io.stdin:read("*l") do
	if vim.env.IMSELECT_TEST_WORKER_HANG == "1" then
		vim.uv.sleep(5000)
	else
		io.stdout:write("OK\n")
	end
end
