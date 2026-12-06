-- Move PDF files from ~/Downloads to ~/PDFs.
-- ~/.hammerspoon/init.lua loads this file.
local src = os.getenv("HOME") .. "/Downloads"
local dst = os.getenv("HOME") .. "/PDFs"

local function forward()
  hs.fs.mkdir(dst)
  local ok, iter, dir = pcall(hs.fs.dir, src)
  if not ok then return end
  local names = {}
  for name in iter, dir do
    if name:lower():match("%.pdf$") and hs.fs.attributes(src .. "/" .. name, "mode") == "file" then
      table.insert(names, name)
    end
  end
  for _, name in ipairs(names) do
    local base, ext = name:match("^(.*)%.(.-)$")
    local target, n = dst .. "/" .. name, 1
    -- Do not replace a file that has the same name.
    while hs.fs.attributes(target) do
      target = string.format("%s/%s-%d.%s", dst, base, n, ext)
      n = n + 1
    end
    os.rename(src .. "/" .. name, target)
  end
end

-- A global keeps the watcher from garbage collection.
ForwardPDFsWatcher = hs.pathwatcher.new(src, forward):start()
forward()
