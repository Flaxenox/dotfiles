-- Dynamic Island pill tabline (zero extra plugin bloat, synced to Matugen)
local M = {}

local function get_buf_info()
  local items = {}
  local cur = vim.api.nvim_get_current_buf()
  for _, buf in ipairs(vim.api.nvim_list_bufs()) do
    if vim.bo[buf].buflisted and vim.api.nvim_buf_is_valid(buf) then
      local name = vim.api.nvim_buf_get_name(buf)
      local fname = name ~= "" and vim.fn.fnamemodify(name, ":t") or "[new]"
      local icon = ""
      if _G.MiniIcons then
        local ok, ic = pcall(MiniIcons.get, "file", fname)
        if ok and ic then
          icon = ic .. " "
        end
      end
      items[#items + 1] = {
        buf = buf,
        name = fname,
        icon = icon,
        active = (buf == cur),
        modified = vim.bo[buf].modified,
      }
    end
  end
  return items
end

function M.render()
  local items = get_buf_info()
  if #items == 0 then
    return ""
  end

  local parts = { "%#IslandFill#" }
  for _, it in ipairs(items) do
    local dot = it.modified and " ●" or ""
    local label = " " .. it.icon .. it.name .. dot .. " "
    if it.active then
      parts[#parts + 1] = "%#IslandPillActiveCap#%#IslandPillActive#" .. label .. "%#IslandPillActiveCap#"
    else
      parts[#parts + 1] = "%#IslandPillIdleCap#%#IslandPillIdle#" .. label .. "%#IslandPillIdleCap#"
    end
    parts[#parts + 1] = "%#IslandFill# "
  end

  -- Right-aligned live clock pill (mirrors the Quickshell top pill!)
  local clock = os.date("%H:%M")
  parts[#parts + 1] = "%=%#IslandPillClockCap#%#IslandPillClock# 󰥔 " .. clock .. " %#IslandPillClockCap#%#IslandFill#"

  return table.concat(parts)
end

function M.setup()
  vim.o.tabline = "%!v:lua.require('core.tabline').render()"
  -- Keep the tiny clock pill updated smoothly every 30s
  local timer = vim.uv.new_timer()
  if timer then
    timer:start(30000, 30000, vim.schedule_wrap(function()
      vim.cmd("redrawtabline")
    end))
  end
end

return M
