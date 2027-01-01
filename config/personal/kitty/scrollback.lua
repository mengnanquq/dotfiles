-- kitty 的 scrollback_pager：把 stdin 里带 ANSI 颜色的回滚内容渲染成只读缓冲区。
-- 用法见 kitty.conf；以 `nvim --clean` 启动，不加载个人配置。
local o = vim.o
o.number, o.relativenumber, o.signcolumn = false, false, "no"
o.laststatus, o.showtabline, o.ruler = 0, 0, false
o.ignorecase, o.smartcase = true, true
o.termguicolors = false -- 沿用 kitty 的 16 色
o.clipboard = "unnamedplus"
o.scrollback = 100000

local src = vim.api.nvim_get_current_buf()
local lines = vim.api.nvim_buf_get_lines(src, 0, -1, false)
while #lines > 1 and lines[#lines] == "" do lines[#lines] = nil end
local buf = vim.api.nvim_create_buf(false, true)
vim.bo[buf].scrollback = 100000
vim.api.nvim_win_set_buf(0, buf)
local chan = vim.api.nvim_open_term(buf, {})
vim.api.nvim_chan_send(chan, table.concat(lines, "\r\n"))
vim.api.nvim_buf_delete(src, { force = true })
vim.keymap.set("n", "q", "<cmd>qa!<cr>", { buffer = buf, nowait = true })
vim.keymap.set("n", "<Esc>", "<cmd>nohlsearch<cr>", { buffer = buf })
vim.schedule(function() vim.cmd("normal! G") end)
